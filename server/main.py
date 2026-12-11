"""VOLTRA server.

ESP32 (hardware/esp32_bridge.py) or MATLAB (replay_csv) sends readings here.
The thermal AI scores each one, and the website and app read the result.

Run:  python -m uvicorn main:app --host 0.0.0.0 --port 8000

Set INGEST_KEY on a public server, so strangers cannot send fake readings.
"""
import hmac
import os
import time
from collections import deque
from datetime import datetime, timezone
from typing import Literal

from fastapi import FastAPI, Header, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from thermal_ai import ThermalAI, after_checkup, seconds_to_critical

INGEST_KEY = os.getenv("INGEST_KEY", "")
GAP_S = 5              # after a break this long, the AI starts a fresh window
CHARGING_AFTER_S = 30  # braking also pushes current in, but never for this long

Num = lambda **k: Field(allow_inf_nan=False, **k)


class Check(BaseModel):
    """The ESP32's battery check-up: see hardware/ev_monitor/checkup.h"""
    phase: Literal["load_off", "fan_on", "done"]
    left: int = Field(ge=0, le=600)
    heating: float | None = Field(default=None, allow_inf_nan=False)
    cooling: float | None = Field(default=None, allow_inf_nan=False)
    verdict: Literal["none", "cell_fault", "hard_use", "blocked", "unsure"]


class Reading(BaseModel):
    soc: float = Num(ge=0, le=100)
    voltage: float = Num()
    current: float = Num()              # + discharging, - charging
    power: float = Num()
    cell_temperature: float = Num()
    ambient_temperature: float = Num()
    temperature_gradient: float = Num()  # degrees C per second
    heat_generation: float = Num()
    check: Check | None = None


app = FastAPI(title="VOLTRA server")
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

ai = ThermalAI()
latest: dict = {}
samples: deque = deque(maxlen=600)
clients: set[WebSocket] = set()
last_reading = 0.0
charging_since: float | None = None


def level(risk: float, temp: float) -> str:
    if risk >= 0.7 or temp >= 60:
        return "critical"
    return "warning" if risk >= 0.4 or temp >= 45 else "normal"


@app.post("/api/ingest")
async def ingest(r: Reading, x_api_key: str = Header(default="")):
    global latest, last_reading, charging_since
    if INGEST_KEY and not hmac.compare_digest(x_api_key.encode(), INGEST_KEY.encode()):
        raise HTTPException(401, "Wrong or missing key")
    now = time.monotonic()
    if now - last_reading > GAP_S:
        ai.reset()
        charging_since = None
    last_reading = now
    charging_since = (charging_since or now) if r.current < -0.5 else None

    risk, source = ai.score({
        "voltage_V": r.voltage, "current_A": r.current, "power_W": r.power,
        "cell_temperature_C": r.cell_temperature, "ambient_temperature_C": r.ambient_temperature,
        "temperature_gradient_C": r.temperature_gradient, "heat_generation_W": r.heat_generation,
    })
    if r.check:
        risk = after_checkup(risk, r.cell_temperature, r.temperature_gradient, r.check.verdict)
    left = seconds_to_critical(r.cell_temperature, r.temperature_gradient)
    latest = {
        "soc": round(r.soc, 2), "voltage": round(r.voltage, 2), "current": round(r.current, 2),
        "power": round(r.power, 2), "temperature": round(r.cell_temperature, 2),
        "ambient_temperature": round(r.ambient_temperature, 2),
        "temperature_gradient": round(r.temperature_gradient, 4),
        "heat_generation": round(r.heat_generation, 3),
        "risk_probability": round(risk, 4), "risk_source": source,
        "time_to_critical_min": None if left is None else round(left / 60, 2),
        "status": level(risk, r.cell_temperature),
        "charging": charging_since is not None and now - charging_since >= CHARGING_AFTER_S,
        "check": r.check.model_dump() if r.check else None,
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }
    samples.append(latest)
    for ws in list(clients):
        try:
            await ws.send_json(latest)
        except Exception:
            clients.discard(ws)
    return latest


@app.get("/")
@app.get("/health")
async def health():
    return {"ok": True, "has_readings": bool(latest)}


@app.get("/api/latest")
@app.get("/live")
async def get_latest():
    return latest


@app.get("/api/history")
async def history():
    return {"samples": list(samples)}


@app.websocket("/ws/live")
async def live(ws: WebSocket):
    await ws.accept()
    clients.add(ws)
    try:
        if latest:
            await ws.send_json(latest)
        while True:
            await ws.receive_text()
    except WebSocketDisconnect:
        pass
    finally:
        clients.discard(ws)
