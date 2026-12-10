"""Trains the thermal AI on healthy MATLAB rides, then tests it on rides it has never seen.

First, in MATLAB:  make_training_data
Then:              python train.py
"""
import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd
import torch

from thermal_model import FEATURES, SEQ_LEN, ThermalBiLSTM, errors

HERE = Path(__file__).parent
DATA = HERE.parent / "data" / "training"
HOLD = 5            # alert only after this many bad seconds in a row
RATE_ALERTS = (0.10, 0.05)   # the simple dT/dt rule, for comparison: as shipped, and at its best
EPOCHS = int(sys.argv[1]) if len(sys.argv) > 1 else 40
rng = np.random.default_rng(36)
torch.manual_seed(36)


def smooth(x, n=5):
    return pd.Series(x).rolling(n, min_periods=1).mean().to_numpy()


def as_sensors_see_it(ride):
    """Adds the noise and delay of the real sensors (ESP32 sketch: 0.125 C steps,
    5-reading average, dT/dt over 10 s)."""
    n = len(ride)
    temp = smooth(np.round((ride.cell_temperature_C + rng.normal(0, .06, n)) / .125) * .125)
    air = smooth(np.round((ride.ambient_temperature_C + rng.normal(0, .06, n)) / .125) * .125)
    volts = smooth(ride.voltage_V + rng.normal(0, .04, n))
    amps = smooth(ride.current_A + rng.normal(0, .06, n))
    rate = np.zeros(n)
    rate[10:] = (temp[10:] - temp[:-10]) / 10
    resistance = rng.uniform(.10, .34)     # how the hardware estimates heat varies
    return np.column_stack([volts, amps, volts * amps, temp, air, rate, amps ** 2 * resistance]).astype("f4")


def load(name):
    df = pd.read_csv(DATA / f"{name}.csv")
    return [(as_sensors_see_it(g), g) for _, g in df.groupby("ride")]


def windows(x, stride=1):
    return torch.tensor(np.lib.stride_tricks.sliding_window_view(x, SEQ_LEN, axis=0).transpose(0, 2, 1)[::stride].copy())


def ride_errors(model, x):
    """One error per second. The first 29 seconds have no answer yet."""
    e = np.full(len(x), np.nan)
    e[SEQ_LEN - 1:] = errors(model, windows((x - mean) / std)).numpy()
    return e


def first_alert(bad):
    run = pd.Series(bad.astype(float)).rolling(HOLD).sum().to_numpy()
    hit = np.flatnonzero(run >= HOLD)
    return int(hit[0]) if len(hit) else None


rides = load("normal")
train, check = rides[:120], rides[120:]
# Also learn the perfect, noise-free readings that MATLAB streams in a demo.
clean = [(g[FEATURES].to_numpy("f4"), g) for _, g in rides]
train, check = train + clean[:120:2], check + clean[120::2]
everything = np.concatenate([x for x, _ in train])
mean, std = everything.mean(0), everything.std(0)

device = "mps" if torch.backends.mps.is_available() else "cpu"
data = torch.cat([windows((x - mean) / std, 3) for x, _ in train])
held = torch.cat([windows((x - mean) / std, 5) for x, _ in check]).to(device)
model = ThermalBiLSTM().to(device)
opt = torch.optim.Adam(model.parameters(), 1e-3)
sched = torch.optim.lr_scheduler.OneCycleLR(opt, 3e-3, total_steps=EPOCHS * (len(data) // 256))
for epoch in range(EPOCHS):
    model.train()
    order = torch.randperm(len(data))
    for i in range(len(data) // 256):
        x = data[order[i * 256:(i + 1) * 256]].to(device)
        loss = ((model(x) - x) ** 2).mean()
        opt.zero_grad(); loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
        opt.step(); sched.step()
    if epoch % 5 == 4:
        model.eval()
        with torch.no_grad():
            print(f"epoch {epoch + 1:3d}  train {loss.item():.4f}  unseen {((model(held) - held) ** 2).mean().item():.4f}", flush=True)
model.eval().cpu()

# Limits come from healthy rides that were not used for training.
e = np.concatenate([ride_errors(model, x)[SEQ_LEN:] for x, _ in check])
held_for = lambda x: pd.Series(ride_errors(model, x)).rolling(HOLD).min().max()
tau_warning = 1.5 * float(max(held_for(x) for x, _ in check))   # 1.5x the worst healthy moment
tau_critical = tau_warning * 6

# Test
normal, fault = load("test_normal"), load("test_fault")
fa_ai = sum(first_alert(np.nan_to_num(ride_errors(model, x)) > tau_warning) is not None for x, _ in normal)
fa_rule = {r: sum(first_alert(x[:, 5] >= r) is not None for x, _ in normal) for r in RATE_ALERTS}
rows = []
for x, g in fault:
    err, start = np.nan_to_num(ride_errors(model, x)), float(g.fault_starts_s.iloc[0])
    true = g.cell_temperature_C.to_numpy()
    over = np.flatnonzero(true >= 60)
    ai = first_alert(err > tau_warning)
    rows.append({"start": start, "ai": ai, "ai_temp": None if ai is None else float(true[ai]),
                 "rule": {r: first_alert(x[:, 5] >= r) for r in RATE_ALERTS}, "t60": int(over[0]) if len(over) else None,
                 "err60": float(err[over[0]]) if len(over) else None})
hot = [r for r in rows if r["t60"]]
lead = [r["t60"] - r["ai"] for r in hot if r["ai"] is not None]
rule_lead = lambda k: [r["t60"] - r["rule"][k] for r in hot if r["rule"][k] is not None]
early = sum(r["ai"] is not None and r["ai"] < r["start"] for r in rows)
result = {
    "healthy_test_rides": len(normal), "fault_test_rides": len(rows), "fault_rides_that_reach_60C": len(hot),
    "ai": {"faults_caught": sum(r["ai"] is not None for r in rows), "false_alarms": fa_ai, "alarmed_before_fault_began": early,
           "median_warning_before_60C_s": float(np.median(lead)), "shortest_warning_s": min(lead)},
    **{f"rule_dTdt_{k:.2f}": {"faults_caught": sum(r["rule"][k] is not None for r in rows), "false_alarms": fa_rule[k],
       "median_warning_before_60C_s": float(np.median(rule_lead(k))), "shortest_warning_s": min(rule_lead(k))} for k in RATE_ALERTS},
    "median_temp_at_ai_alert_C": round(float(np.median([r["ai_temp"] for r in hot if r["ai_temp"]])), 1),
    "error_healthy_median": float(np.median(e)), "error_at_60C_median": float(np.median([r["err60"] for r in hot])),
}
torch.save(model.state_dict(), HERE / "thermal_bilstm_weights.pth")
SERVER = HERE.parent / "server" / "model"      # the copy the server runs
np.savez_compressed(SERVER / "weights.npz", **{k: v.numpy() for k, v in model.state_dict().items()})
(SERVER / "model_config.json").write_text(json.dumps({
    "features": FEATURES, "seq_len": SEQ_LEN, "hold_s": HOLD, "tau_warning": tau_warning, "tau_critical": tau_critical,
    "scaler_mean": mean.tolist(), "scaler_std": std.tolist()}, indent=2) + "\n")
(HERE / "test_results.json").write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result, indent=2), "\ntau", tau_warning)
