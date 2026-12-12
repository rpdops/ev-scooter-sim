"""Adds the AI's risk score, and the battery check-up, to the website's simulated rides.

Run after `npm run rides` or after training:  python score_rides.py
"""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "server"))
from thermal_ai import ThermalAI, after_checkup  # noqa: E402

KEYS = {"voltage_V": "volts", "current_A": "amps", "power_W": "watts", "cell_temperature_C": "temp",
        "ambient_temperature_C": "ambient", "temperature_gradient_C": "rate", "heat_generation_W": "heat"}
CLI = ROOT / "hardware" / "test" / "checkup_cli"
subprocess.run(["c++", "-std=c++17", "-o", CLI, CLI.with_suffix(".cpp")], check=True)


# The second the rider stops and the check-up starts, as built in matlab/make_checkup_rides.m.
# On the hard-riding ride the retrained AI does not warn at all, so there the rider
# starts the check-up by hand (the ESP32's button) because the pack is 41 C.
STOPS = {"fault": 272, "hard": 33, "blocked": 78}


def run_checkup(ride, start):
    """Runs the ESP32's own check-up code on a ride, starting at the AI's warning."""
    lines = "".join(f"{c} {a} {i} {int(k == start)}\n" for k, (c, a, i) in enumerate(zip(ride["temp"], ride["ambient"], ride["amps"])))
    out = []
    for line in subprocess.run([CLI], input=lines, capture_output=True, text=True, check=True).stdout.splitlines():
        phase, left, heating, cooling, verdict = line.split()
        number = lambda x: None if x == "nan" else float(x)
        out.append(None if phase == "idle" else [phase, int(left), number(heating), number(cooling), verdict])
    return out


for file in sorted((ROOT / "web" / "public" / "rides").glob("*.json")):
    ride, ai = json.loads(file.read_text()), ThermalAI()
    ride["risk"] = [round(ai.score({k: ride[v][i] for k, v in KEYS.items()})[0], 3) for i in range(len(ride["t"]))]
    if file.stem in STOPS:
        start = STOPS[file.stem]
        ride["check"] = run_checkup(ride, start)
        ride["risk"] = [round(after_checkup(r, t, d, c and c[4]), 3) for r, t, d, c in zip(ride["risk"], ride["temp"], ride["rate"], ride["check"])]
        end = next(i for i, c in enumerate(ride["check"]) if c and c[0] == "done")
        print(f"{file.stem:10s} check-up at {start} s, answer at {end} s ({ride['temp'][end]} C): {ride['check'][end]}")
    file.write_text(json.dumps(ride, separators=(",", ":")))
    warn = next((i for i, r in enumerate(ride["risk"]) if r >= .4), None)
    crit = next((i for i, r in enumerate(ride["risk"]) if r >= .7), None)
    print(f"{file.stem:10s} warning at {warn} s, critical at {crit} s")
CLI.unlink()
