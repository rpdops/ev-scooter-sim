"""Sends live ESP32 readings from USB to the battery server.

Setup (once):     python -m pip install pyserial
To the website:   python esp32_bridge.py --online      (asks for the key)
To this laptop:   python esp32_bridge.py               (a server on this laptop)
Pick a port:      add --port COM20

Works with both of our sketches: hardware/ev_monitor, and the bring-up sketch that
prints "DATA," lines. Close the Arduino Serial Monitor first: only one program can
use the USB port. Every reading is also saved in data/hardware/ as a CSV.
"""
import argparse
import csv
import getpass
import json
import math
import os
import time
import urllib.error
import urllib.request
from collections import deque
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
ONLINE = "https://voltra-server.onrender.com"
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


class BringUp:
    """Reads the bring-up sketch's lines: DATA,millis,V,I,P,Tcell,Tair,grad,heat,STATUS

    That sketch does not smooth its readings, and the AI expects smooth ones: without
    this, sensor noise alone can set off a warning. So this does what ev_monitor does:
    a 5-reading average, and heating rate measured over 10 seconds.
    """
    OCV = [(3.00, 0), (3.30, 5), (3.42, 10), (3.52, 20), (3.58, 30), (3.63, 40), (3.69, 50),
           (3.79, 60), (3.89, 70), (3.99, 80), (4.08, 90), (4.20, 100)]  # one cell: volts, % charge

    def __init__(self):
        self.reset()

    def reset(self):
        self.last = {name: deque(maxlen=5) for name in ("volts", "amps", "cell", "air")}
        self.past = deque(maxlen=11)
        self.soc = None

    def resting_charge(self, volts, amps):
        """Charge from voltage, but only while almost no current flows.

        Under load the voltage sags, and it springs back when the load stops, so a
        reading taken then would make the charge jump down and up again."""
        if volts < 5:
            return 0.0
        if self.soc is None:
            self.soc = self.charge(volts)
        elif abs(amps) < 0.5:
            # The ESP32 reads voltage with about 0.4 V of drift. Nothing on the rig charges
            # the pack, so let the charge fall freely but climb only 1% a minute.
            self.soc = min(self.charge(volts), self.soc + 1 / 60)
        return self.soc

    def smooth(self, name, value):
        self.last[name].append(value)
        return sum(self.last[name]) / len(self.last[name])

    def charge(self, volts):
        v = volts / 4
        if v <= self.OCV[0][0]:
            return 0.0
        for (v0, s0), (v1, s1) in zip(self.OCV, self.OCV[1:]):
            if v <= v1:
                return s0 + (s1 - s0) * (v - v0) / (v1 - v0)
        return 100.0

    def parse(self, line):
        """A dict like parse() gives, "sensors" if the sensors have failed, or None."""
        parts = [p.strip() for p in line.strip().split(",")]
        if parts[0] != "DATA":
            return None
        if any("FAULT" in p.upper() for p in parts):
            return "sensors"
        try:
            ms, volts, amps, _, cell, air = [float(p) for p in parts[1:7]]
        except ValueError:
            return None
        if not all(map(math.isfinite, (ms, volts, amps, cell, air))):
            return "sensors"
        second = ms / 1000
        if self.past and not 0 < second - self.past[-1][0] < 5:
            self.reset()                             # the ESP32 restarted, or readings were missed
        volts, amps = self.smooth("volts", volts), self.smooth("amps", amps)
        cell, air = self.smooth("cell", cell), self.smooth("air", air)
        self.past.append((second, cell))
        (t0, c0), full = self.past[0], len(self.past) == 11
        rate = (cell - c0) / (second - t0) if full else 0.0
        return dict(zip(COLUMNS, [int(second), volts, amps, volts * amps, cell, air, rate, amps ** 2 * 0.32,
                                  self.resting_charge(volts, amps), 0.0, 0]))


def find_port():
    ports = list(list_ports.comports())
    boards = [p.device for p in ports if p.vid in USB_CHIPS]
    if len(boards) == 1:
        return boards[0]
    print("Could not pick the ESP32's port. Ports found:")
    for p in ports:
        print(f"  {p.device}   {p.description}")
    raise SystemExit("Plug in the ESP32, or choose one with --port")


def post(server, path, body, key):
    headers = {"Content-Type": "application/json"}
    if key:
        headers["X-API-Key"] = key
    req = urllib.request.Request(server.rstrip("/") + path, json.dumps(body).encode(), headers)
    with urllib.request.urlopen(req, timeout=5) as res:
        return json.load(res)


def send(server, row, key, check=None):
    body = {name: row[col] for name, col in FIELDS.items()}
    body["soc"] = max(0.0, min(100.0, body["soc"]))
    body["source"], body["t"] = "hardware", row["time_s"]
    if check:
        body["check"] = check
    return post(server, "/api/ingest", body, key)


def wake(server):
    """The free online server sleeps when unused, and takes about a minute to wake."""
    print(f"Waking {server} ...", flush=True)
    for _ in range(3):
        try:
            with urllib.request.urlopen(server.rstrip("/") + "/health", timeout=60):
                print("The server is on.")
                return
        except (OSError, ValueError) as err:
            print(f"  not yet: {err}", flush=True)
            time.sleep(2)
    print("The server did not answer. Carrying on: readings are still saved on this laptop.")


def run(port, args, log, writer):
    last_toggle = last_check = last_problem = 0.0
    check, check_at = None, 0.0
    bring_up = BringUp()
    backwards_since = None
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
            if "brownout" in line.lower():
                print("!! ESP32 power dropped and it restarted. Try another USB cable or port.")
            old_sketch = line.startswith("DATA")
            row = bring_up.parse(line) if old_sketch else parse(line)
            if row == "sensors" or line.startswith("#fault,all"):
                if time.time() - last_problem > 2:
                    last_problem = time.time()
                    print("!! No temperature reading. Check the sensor wires.")
                    try:
                        post(args.server, "/api/problem", {"source": "hardware", "message": "The temperature sensors are not answering."}, args.key)
                    except (OSError, ValueError):
                        pass
                continue
            if line.startswith("#fault,"):
                print(f"!! Temperature sensor {line.strip()[7:]} is not answering. Using the others.")
            if row is None:
                continue
            if args.no_current:
                # Nothing is wired through the current sensor, so its reading is only the
                # sensor's own drift (it moves when the relays pull the USB power down).
                row["current_A"] = row["power_W"] = row["heat_generation_W"] = 0.0
            elif args.flip_current:
                row["current_A"], row["power_W"] = -row["current_A"], -row["power_W"]
            # Nothing on the rig charges the pack, so a steady negative current means the
            # current sensor's two thick wires are the wrong way round.
            if row["current_A"] < -2:
                backwards_since = backwards_since or time.time()
                if time.time() - backwards_since > 10:
                    print("!! The current reads below -2 A for 10 s. If nothing is wired to the current sensor's"
                          " IP+ and IP-, restart with --no-current. If it is, swap them or use --flip-current.")
                    backwards_since = time.time() + 50  # say it once a minute
            else:
                backwards_since = None
            writer.writerow([datetime.now().isoformat(timespec="seconds")] + [row[c] for c in COLUMNS])
            log.flush()
            if usb.in_waiting > 150:
                continue  # behind: skip to the newest reading
            text = (f"{row['cell_temperature_C']:5.1f} C  dT/dt {row['temperature_gradient_C']:+.3f}"
                    f"  {row['voltage_V']:5.2f} V  {row['current_A']:+5.1f} A")
            if row["voltage_V"] < 5:
                text += "  (no battery voltage)"
            try:
                now_checking = check if time.time() - check_at < 3 else None
                reply = send(args.server, row, args.key, now_checking)
                print(f"{text}  -> server says {reply.get('status', 'ok')}" + (f"  check-up: {now_checking['phase']} {now_checking['verdict']}" if now_checking else ""))
                # The AI is worried, so ask the ESP32 to test the battery.
                if not old_sketch and reply.get("risk_source") == "ai" and reply.get("status") != "normal" and not now_checking and time.time() - last_check > CHECK_EVERY:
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
    ap.add_argument("--online", action="store_true", help=f"send to the website, through {ONLINE}")
    ap.add_argument("--flip-current", action="store_true",
                    help="the current sensor is wired the wrong way round: turn its readings over")
    ap.add_argument("--no-current", action="store_true",
                    help="nothing is wired through the current sensor: send 0 A instead of its drift")
    ap.add_argument("--key", help="the server's key. Better: leave this out and type it when asked")
    args = ap.parse_args()
    if args.online:
        args.server = ONLINE
    args.key = args.key or os.getenv("EV_KEY")
    if args.server.startswith("https") and not args.key:
        args.key = getpass.getpass("Server key (INGEST_KEY on Render). Nothing shows as you type: ").strip()
    port = args.port or find_port()
    if args.server.startswith("https"):
        wake(args.server)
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
