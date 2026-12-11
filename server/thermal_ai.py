"""Runs the trained thermal AI with plain NumPy, so the server needs no PyTorch.

The weights come from model/train.py. See model/thermal_model.py for the design.
"""
import json
import math
from collections import deque
from pathlib import Path

import numpy as np

HERE = Path(__file__).parent / "model"
CONFIG = json.loads((HERE / "model_config.json").read_text())
W = dict(np.load(HERE / "weights.npz"))
FEATURES = CONFIG["features"]
SEQ_LEN, HOLD = CONFIG["seq_len"], CONFIG["hold_s"]
TAU_WARNING, TAU_CRITICAL = CONFIG["tau_warning"], CONFIG["tau_critical"]
MEAN, STD = np.array(CONFIG["scaler_mean"]), np.array(CONFIG["scaler_std"])

WARM_C, CRITICAL_C, RATE_ALERT = 45.0, 60.0, 0.10
MIN_PACK_V = 5.0    # below this there is no battery connected


def _sigmoid(x):
    return 1 / (1 + np.exp(-x))


def _layer(x, part, layer, reverse=False):
    end = f"l{layer}" + ("_reverse" if reverse else "")
    wi, wh = W[f"{part}.weight_ih_{end}"], W[f"{part}.weight_hh_{end}"]
    bias = W[f"{part}.bias_ih_{end}"] + W[f"{part}.bias_hh_{end}"]
    n = wh.shape[1]
    h, c, out = np.zeros(n), np.zeros(n), np.zeros((len(x), n))
    for t in (range(len(x) - 1, -1, -1) if reverse else range(len(x))):
        z = wi @ x[t] + wh @ h + bias
        i, f, g, o = _sigmoid(z[:n]), _sigmoid(z[n:2 * n]), np.tanh(z[2 * n:3 * n]), _sigmoid(z[3 * n:])
        c = f * c + i * g
        h = o * np.tanh(c)
        out[t] = h
    return out


def rebuild_error(window):
    """How unlike a healthy ride the last 30 readings look."""
    x = (np.asarray(window) - MEAN) / STD
    h = x
    for layer in (0, 1):
        h = np.hstack([_layer(h, "encoder", layer), _layer(h, "encoder", layer, reverse=True)])
    a = h @ W["attention.weight"][0] + W["attention.bias"][0]
    a = np.exp(a - a.max())
    summary = (a / a.sum()) @ h
    d = np.tile(summary, (len(x), 1))
    for layer in (0, 1):
        d = _layer(d, "decoder", layer)
    return float(((d @ W["output_layer.weight"].T + W["output_layer.bias"] - x) ** 2).mean())


def combine(error, temp, rate):
    """One risk number from 0 to 1. 0.4 is a warning, 0.7 is critical.

    The AI can raise a warning on its own. Critical also needs real heat, so one
    odd reading cannot set off the full alarm. The fixed limits always apply.
    """
    risk = 0.0
    if temp >= WARM_C:
        risk = 0.4 + 0.3 * (temp - WARM_C) / (CRITICAL_C - WARM_C)
    if rate >= RATE_ALERT:
        risk = max(risk, 0.45)
    if error is not None:
        if error < TAU_WARNING:
            ai = 0.39 * error / TAU_WARNING
        else:
            ai = 0.4 + 0.29 * min(1, math.log(error / TAU_WARNING) / math.log(TAU_CRITICAL / TAU_WARNING))
            if error >= TAU_CRITICAL and temp >= 50:
                ai = 0.75
        risk = max(risk, ai)
    return min(1.0, risk)


def after_checkup(risk, temp, rate, verdict):
    """The battery check-up has the last word over the AI, but never over the fixed limits."""
    if verdict == "cell_fault":
        return max(risk, 0.9)
    if verdict in ("hard_use", "blocked"):
        return max(0.4, combine(None, temp, rate))
    return risk


class ThermalAI:
    """Keeps the last 30 seconds and scores each new reading."""

    def __init__(self):
        self.reset()

    def reset(self):
        self.window = deque(maxlen=SEQ_LEN)
        self.recent = deque(maxlen=HOLD)

    def score(self, reading):
        """reading: dict with the 7 FEATURES. Returns (risk, source)."""
        temp, rate = reading["cell_temperature_C"], reading["temperature_gradient_C"]
        if reading["voltage_V"] < MIN_PACK_V:
            self.reset()                      # no battery: the AI has nothing to judge
            return combine(None, temp, rate), "rules"
        self.window.append([reading[f] for f in FEATURES])
        if len(self.window) < SEQ_LEN:
            return combine(None, temp, rate), "warming up"
        self.recent.append(rebuild_error(self.window))
        # An odd reading must last a few seconds before it counts.
        steady = min(min(self.recent), TAU_WARNING * 0.99 if len(self.recent) < HOLD else math.inf)
        return combine(steady, temp, rate), "ai"


def seconds_to_critical(temp, rate):
    if temp >= CRITICAL_C:
        return 0.0
    return (CRITICAL_C - temp) / rate if rate >= 0.02 else None
