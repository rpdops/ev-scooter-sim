"""Adds the AI's risk score to the website's simulated rides.

Run after `npm run rides` or after training:  python score_rides.py
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "server"))
from thermal_ai import ThermalAI  # noqa: E402

KEYS = {"voltage_V": "volts", "current_A": "amps", "power_W": "watts", "cell_temperature_C": "temp",
        "ambient_temperature_C": "ambient", "temperature_gradient_C": "rate", "heat_generation_W": "heat"}
for file in sorted((ROOT / "web" / "public" / "rides").glob("*.json")):
    ride, ai = json.loads(file.read_text()), ThermalAI()
    ride["risk"] = [round(ai.score({k: ride[v][i] for k, v in KEYS.items()})[0], 3) for i in range(len(ride["t"]))]
    file.write_text(json.dumps(ride, separators=(",", ":")))
    warn = next((i for i, r in enumerate(ride["risk"]) if r >= .4), None)
    crit = next((i for i, r in enumerate(ride["risk"]) if r >= .7), None)
    print(f"{file.stem:10s} warning at {warn} s, critical at {crit} s")
