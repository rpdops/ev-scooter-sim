"""Tests the battery check-up on simulated batteries.

Run:  uv run --with numpy python hardware/test/test_checkup.py 100

Four kinds of ride. The thermal AI watches each one. If it warns, the check-up runs
and has to say why the battery is hot:
  fault        one cell develops a growing internal short
  small fault  one cell makes a steady 0.5 to 3 W of extra heat
  hard use     a worn pack on a hard climb, no fault
  blocked      a hard climb with no airflow, no fault

The cell has a hot core under a cooler surface, because the sensor sits on the
surface and lags. The main MATLAB model leaves that out.
"""
import json
import subprocess
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "server"))
sys.dont_write_bytecode = True
from thermal_ai import FEATURES, ThermalAI  # noqa: E402

rng = np.random.default_rng(36)
SOC = [0, .05, .10, .20, .30, .40, .50, .60, .70, .80, .90, 1, 1.05]          # from scooter_params.m
OCV = [3, 3.3, 3.42, 3.52, 3.58, 3.63, 3.69, 3.79, 3.89, 3.99, 4.08, 4.2, 4.35]
t = np.arange(601)


def ride(v, grade, amb, cool, soc, worn, fault, stop=None, fan=3.0, core_to_can=3.0):
    a = np.r_[0, np.diff(v)]
    force = .015 * 200 * 9.81 * np.cos(grade) * (v > .1) + 200 * 9.81 * np.sin(grade) + .5 * 1.15 * .5 * v**2 + 210 * a
    wheel = force * v
    power = np.clip(np.where(wheel < 0, wheel * .4, wheel / .85), -1500, 8500) + 60
    if stop is not None:
        power[stop:] = 0                                        # the relay opens
    core = can = amb
    out = np.zeros((len(v), 5))
    for k, p in enumerate(power / 224):
        r, ocv = .03 * worn, np.interp(soc, SOC, OCV)
        i = (ocv - np.sqrt(max(0, ocv**2 - 4 * r * p))) / (2 * r)
        air = cool * fan if stop is not None and k >= stop + 60 else cool
        out[k] = (ocv - i * r) * 4, i, can, amb, i * i * r * 4
        flow = (core - can) / core_to_can
        core += (i * i * r + fault[k] - flow) / 56
        can += (flow - .0424 * air * (can - amb)) / 14
        soc -= i / 3600 / 4.8
    return out


def sensors(x, r):
    smooth = lambda y: np.convolve(np.r_[np.full(4, y[0]), y], np.ones(5) / 5, "valid")
    noisy = lambda y, s: smooth(y + rng.normal(0, s, len(y)))
    step = lambda y: smooth(np.round((y + rng.normal(0, .06, len(y))) / .125) * .125)
    volts, amps, temp, air = noisy(x[:, 0], .04), noisy(x[:, 1], .06), step(x[:, 2]), step(x[:, 3])
    rate = np.zeros(len(x))
    rate[10:] = (temp[10:] - temp[:-10]) / 10
    return np.column_stack([volts, amps, volts * amps, temp, air, rate, amps**2 * r])


def first_warning(x):
    ai = ThermalAI()
    return next((k for k, row in enumerate(x) if ai.score(dict(zip(FEATURES, row)))[0] >= .4), None)


def battery(kind):
    v, amb, soc, none = np.minimum(rng.uniform(9, 15), t), rng.uniform(22, 42), rng.uniform(.4, .9), np.zeros(601)
    climb = np.full(601, rng.uniform(.06, .09))
    if kind == "hard use":
        return v, climb, amb, rng.uniform(.4, 1), soc, rng.uniform(1.8, 2.8), none
    if kind == "blocked":
        return v, climb, amb, rng.uniform(.02, .15), soc, rng.uniform(1.2, 2), none
    begins = rng.integers(120, 260)
    heat = np.minimum(8 + 12 * rng.random(), np.maximum(0, rng.uniform(.03, .15) * (t - begins)))
    if kind == "small fault":
        heat = np.where(t > begins, rng.uniform(.5, 3), 0.)
    return v, np.full(601, rng.uniform(0, .03)), amb, rng.uniform(.4, 1), soc, rng.uniform(1, 1.4), heat


if __name__ == "__main__":
    count = int(sys.argv[1]) if len(sys.argv) > 1 else 40
    cli = ROOT / "hardware" / "test" / "checkup_cli"
    subprocess.run(["c++", "-std=c++17", "-Wall", "-o", cli, cli.with_suffix(".cpp")], check=True)
    results = {}
    for kind in ("fault", "small fault", "hard use", "blocked"):
        answers, rates = {}, []
        for _ in range(count):
            b, r = battery(kind), rng.uniform(.10, .34)
            at = first_warning(sensors(ride(*b), r))
            if at is None or at > 475:
                answers["AI did not warn"] = answers.get("AI did not warn", 0) + 1
                continue
            x = sensors(ride(*b, stop=at, fan=1 if kind == "blocked" else 3), r)
            lines = "".join(f"{row[3]:.3f} {row[4]:.3f} {row[1]:.3f} {int(k == at)}\n" for k, row in enumerate(x))
            out = subprocess.run([cli], input=lines, capture_output=True, text=True, check=True).stdout
            _, _, heating, cooling, verdict = out.split("\n")[-2].split()
            answers[verdict] = answers.get(verdict, 0) + 1
            rates.append((float(heating), float(cooling)))
        results[kind] = answers
        q = np.nanpercentile(np.array(rates), [0, 50, 100], axis=0)
        print(f"{kind:12s} {answers}   heating {q[:, 0].round(4)}   cooling {q[:, 1].round(5)}", flush=True)
    cli.unlink()
    out = {"rides_each": count, **results}
    (ROOT / "hardware" / "test" / "results.json").write_text(json.dumps(out, indent=2) + "\n")
