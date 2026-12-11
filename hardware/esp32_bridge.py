"""Sends live ESP32 readings from USB to the battery server.

Setup (once):  python -m pip install pyserial
Run:           python esp32_bridge.py
Other server:  python esp32_bridge.py --server https://my-server.example
Pick a port:   python esp32_bridge.py --port COM20

Close the Arduino Serial Monitor first: only one program can use the USB port.
Every reading is also saved in data/hardware/ as a CSV.
"""
import argparse
import csv
import json
import math
import time
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path

import serial
from serial.tools import list_ports

# The columns the ESP32 sketch prints in CSV mode ("m" command).
COLUMNS = ["time_s", "voltage_V", "current_A", "power_W", "cell_temperature_C",
           "ambient_temperature_C", "temperature_gradient_C", "heat_generation_W",
           "SOC_percent", "risk", "alert_level"]
# Name the server expects -> ESP32 column
FIELDS = {"soc": "SOC_percent", "voltage": "voltage_V", "current": "current_A", "power": "power_W",
          "cell_temperature": "cell_temperature_C", "ambient_temperature": "ambient_temperature_C",
          "temperature_gradient": "temperature_gradient_C", "heat_generation": "heat_generation_W"}
CHECK_COLUMNS = ["phase", "left", "heating", "cooling", "verdict"]  # the sketch's #check lines
CHECK_EVERY = 240  # seconds. The AI does not ask for check-ups more often than this
USB_CHIPS = {0x10C4, 0x1A86, 0x0403, 0x303A}  # chips used on ESP32 boards


def parse(line):
    """One CSV line -> dict, or None if it is anything else."""
    parts = line.strip().split(",")
    if len(parts) != len(COLUMNS):
        return None
    try:
        values = [float(p) for p in parts]
    except ValueError:
        return None
    if not all(math.isfinite(v) for v in values):
        return None
    return dict(zip(COLUMNS, values))


def parse_check(line):
    """One "#check,..." line -> dict, or None."""
    parts = line.strip().split(",")
    if parts[0] != "#check" or len(parts) != 6:
        return None
    try:
        numbers = [float(p) for p in parts[2:5]]
    except ValueError:
        return None
    left, heating, cooling = [n if math.isfinite(n) else None for n in numbers]
    return dict(zip(CHECK_COLUMNS, [parts[1], int(left or 0), heating, cooling, parts[5]]))


def find_port():
    ports = list(list_ports.comports())
    boards = [p.device for p in ports if p.vid in USB_CHIPS]
    if len(boards) == 1:
        return boards[0]
    print("Could not pick the ESP32's port. Ports found:")
    for p in ports:
        print(f"  {p.device}   {p.description}")
    raise SystemExit("Plug in the ESP32, or choose one with --port")


def send(server, row, key, check=None):
    body = {name: row[col] for name, col in FIELDS.items()}
    body["soc"] = max(0.0, min(100.0, body["soc"]))
    if check:
        body["check"] = check
    headers = {"Content-Type": "application/json"}
    if key:
        headers["X-API-Key"] = key
    req = urllib.request.Request(server.rstrip("/") + "/api/ingest", json.dumps(body).encode(), headers)
    with urllib.request.urlopen(req, timeout=5) as res:
        return json.load(res)


def run(port, args, log, writer):
    last_toggle = last_check = 0.0
    check, check_at = None, 0.0
    with serial.Serial(port, 115200, timeout=2) as usb:
        print(f"Reading {port}, sending to {args.server}. Ctrl+C stops.")
        while True:
            line = usb.readline().decode("utf-8", "ignore")
            if line.startswith("========") and time.time() - last_toggle > 4:
                usb.write(b"m\n")  # the sketch is in report mode: switch it to CSV
                last_toggle = time.time()
            if line.startswith("#check"):
                check, check_at = parse_check(line), time.time()
                continue
            row = parse(line)
            if row is None:
                continue
            writer.writerow([datetime.now().isoformat(timespec="seconds")] + [row[c] for c in COLUMNS])
            log.flush()
            if usb.in_waiting > 150:
                continue  # behind: skip to the newest reading
            text = f"{row['cell_temperature_C']:5.1f} C  dT/dt {row['temperature_gradient_C']:+.3f}  {row['voltage_V']:5.2f} V"
            if row["voltage_V"] < 5:
                text += "  (no battery voltage)"
            try:
                now_checking = check if time.time() - check_at < 3 else None
                reply = send(args.server, row, args.key, now_checking)
                print(f"{text}  -> server says {reply.get('status', 'ok')}" + (f"  check-up: {now_checking['phase']} {now_checking['verdict']}" if now_checking else ""))
                # The AI is worried, so ask the ESP32 to test the battery.
                if reply.get("risk_source") == "ai" and reply.get("status") != "normal" and not now_checking and time.time() - last_check > CHECK_EVERY:
                    usb.write(b"c\n")
                    last_check = time.time()
            except urllib.error.HTTPError as err:
                print(f"{text}  -> server refused it: {err.code} {err.read()[:200].decode('utf-8', 'ignore')}")
            except (OSError, ValueError) as err:
                print(f"{text}  -> server not reachable: {err}")


def main():
    ap = argparse.ArgumentParser(description="Sends ESP32 readings from USB to the battery server.")
    ap.add_argument("--server", default="http://127.0.0.1:8000")
    ap.add_argument("--port", help="for example COM20 or /dev/cu.usbserial-0001")
    ap.add_argument("--key", help="API key, if the server needs one")
    args = ap.parse_args()
    port = args.port or find_port()
    folder = Path(__file__).resolve().parent.parent / "data" / "hardware"
    folder.mkdir(parents=True, exist_ok=True)
    with open(folder / f"{datetime.now():%Y-%m-%d_%H%M%S}.csv", "w", newline="") as log:
        writer = csv.writer(log)
        writer.writerow(["clock"] + COLUMNS)
        while True:
            try:
                run(port, args, log, writer)
            except serial.SerialException as err:
                print(f"USB problem: {err}. Trying again in 2 s.")
                time.sleep(2)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\nStopped.")
