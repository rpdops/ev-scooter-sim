"""Trains the fire-risk AI on MATLAB rides across every condition, then tests it.

First, in MATLAB:  make_risk_data
Then:              python train_risk.py        (about 10 minutes on a laptop)

Writes the server's copy (server/model/), the PyTorch weights, and test_results.json.
"""
import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd
import torch

from thermal_model import FEATURES, HORIZON, SEQ_LEN, ThermalRiskNet, target

HERE = Path(__file__).parent
DATA = HERE.parent / "data"
HOLD = 5            # a warning counts after this many seconds in a row
EPOCHS = int(sys.argv[1]) if len(sys.argv) > 1 else 12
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


def label(g):
    return target(g.cell_temperature_C.to_numpy(), g.voltage_V.to_numpy() / 4)


def load(name, noisy=True):
    df = pd.read_csv(DATA / "training" / f"{name}.csv")
    out = []
    for _, g in df.groupby("ride"):
        y = label(g)
        out.append((g[FEATURES].to_numpy("f4"), y, g))                 # what MATLAB streams
        if noisy:
            out.append((as_sensors_see_it(g), y, g))                   # what the hardware sends
    return out


def windows(x, stride=1):
    return np.lib.stride_tricks.sliding_window_view(x, SEQ_LEN, axis=0).transpose(0, 2, 1)[::stride]


def predict(model, x):
    """One risk per second. The first 29 seconds have no answer yet."""
    p = np.full(len(x), np.nan)
    with torch.no_grad():
        p[SEQ_LEN - 1:] = model(torch.tensor(((windows(x) - mean) / std).astype("f4"))).numpy()
    return p


def first(bad):
    run = pd.Series(np.asarray(bad, float)).rolling(HOLD).sum().to_numpy()
    hit = np.flatnonzero(run >= HOLD)
    return int(hit[0]) - HOLD + 1 if len(hit) else None


rides = load("risk_train")
split = int(len(rides) * 0.85)
train, check = rides[:split], rides[split:]
everything = np.concatenate([x for x, _, _ in train])
mean, std = everything.mean(0), everything.std(0) + 1e-6

xs = np.concatenate([windows(x, 3) for x, _, _ in train])
ys = np.concatenate([y[SEQ_LEN - 1:][::3] for _, y, _ in train])
X = torch.tensor(((xs - mean) / std).astype("f4"))
Y = torch.tensor(ys)
held_x = torch.tensor(((np.concatenate([windows(x, 7) for x, _, _ in check]) - mean) / std).astype("f4"))
held_y = torch.tensor(np.concatenate([y[SEQ_LEN - 1:][::7] for _, y, _ in check]))
print(f"{len(X)} training windows, {len(held_x)} held back", flush=True)

device = "mps" if torch.backends.mps.is_available() else "cpu"
model = ThermalRiskNet().to(device)
opt = torch.optim.Adam(model.parameters(), 1e-3)
steps = EPOCHS * (len(X) // 256)
sched = torch.optim.lr_scheduler.OneCycleLR(opt, 3e-3, total_steps=steps)
for epoch in range(EPOCHS):
    model.train()
    order = torch.randperm(len(X))
    for i in range(len(X) // 256):
        b = order[i * 256:(i + 1) * 256]
        x, y = X[b].to(device), Y[b].to(device)
        loss = ((model(x) - y) ** 2).mean()
        opt.zero_grad(); loss.backward()
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
        opt.step(); sched.step()
    model.eval()
    with torch.no_grad():
        err = (model(held_x.to(device)).cpu() - held_y).abs().mean().item()
    print(f"epoch {epoch + 1:3d}  train {loss.item():.4f}  unseen mean error {err:.3f}", flush=True)
model.eval().cpu()

# ---- Test on rides it never saw ----
test = load("risk_test")
rows = []
for x, y, g in test:
    p = predict(model, x)
    temp = g.cell_temperature_C.to_numpy()
    ok = ~np.isnan(p)
    rows.append({
        "mae": float(np.abs(p[ok] - y[ok]).mean()),
        "should_warn": bool((risk_now := y >= 0.4).any()),
        "ai_warn": first(np.nan_to_num(p) >= 0.4),
        "truth_warn": first(risk_now),
        "rule45": first(temp >= 45), "t60": int(np.argmax(temp >= 60)) if (temp >= 60).any() else None,
        "ai_crit": first(np.nan_to_num(p) >= 0.7),
        "fault": not np.isnan(g.fault_starts_s.iloc[0]),
    })
calm = [r for r in rows if not r["should_warn"]]
warn = [r for r in rows if r["should_warn"]]
hot60 = [r for r in rows if r["t60"] is not None]
lead45 = [r["rule45"] - r["ai_warn"] for r in warn if r["rule45"] is not None and r["ai_warn"] is not None]
lead60 = [r["t60"] - r["ai_warn"] for r in hot60 if r["ai_warn"] is not None]
result = {
    "test_rides": len(rows), "horizon_s": HORIZON,
    "mean_error": round(float(np.mean([r["mae"] for r in rows])), 3),
    "calm_rides": len(calm), "false_warnings_on_calm_rides": sum(r["ai_warn"] is not None for r in calm),
    "risky_rides": len(warn), "risky_rides_warned": sum(r["ai_warn"] is not None for r in warn),
    "warned_before_the_45C_rule": sum(l > 0 for l in lead45), "of_rides_that_reach_45C": len(lead45),
    "median_s_before_45C_rule": float(np.median(lead45)) if lead45 else None,
    "rides_reaching_60C": len(hot60), "median_warning_s_before_60C": float(np.median(lead60)) if lead60 else None,
    "shortest_warning_s_before_60C": int(min(lead60)) if lead60 else None,
}

# ---- The 8 condition rides (never trained on) ----
conditions = {}
for f in sorted(DATA.glob("condition_*.csv")):
    g = pd.read_csv(f)
    p, y = predict(model, g[FEATURES].to_numpy("f4")), label(g)
    conditions[f.stem.replace("condition_", "")] = {
        "peak_C": round(float(g.cell_temperature_C.max()), 1),
        "ai_risk_at": {s: round(float(p[s]), 2) for s in (30, 60, 120, 240, 300, 450, 600) if s < len(p)},
        "true_risk_at": {s: round(float(y[s]), 2) for s in (30, 60, 120, 240, 300, 450, 600) if s < len(y)},
        "ai_warning_s": first(np.nan_to_num(p) >= 0.4), "ai_critical_s": first(np.nan_to_num(p) >= 0.7)}
result["conditions"] = conditions

torch.save(model.state_dict(), HERE / "thermal_risk_weights.pth")
SERVER = HERE.parent / "server" / "model"      # the copy the server runs
np.savez_compressed(SERVER / "risk_weights.npz", **{k: v.numpy() for k, v in model.state_dict().items()})
(SERVER / "risk_config.json").write_text(json.dumps({
    "kind": "risk", "features": FEATURES, "seq_len": SEQ_LEN, "hold_s": HOLD, "horizon_s": HORIZON,
    "scaler_mean": mean.tolist(), "scaler_std": std.tolist()}, indent=2) + "\n")
(HERE / "test_results.json").write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result, indent=2))
