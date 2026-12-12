"""VOLTRA server.

Two things can send readings here, each on its own channel:
  hardware   the ESP32, through hardware/esp32_bridge.py
  matlab     the Simulink model, through matlab/stream_to_website.m or ride_from_website.m
The thermal AI scores every reading, and the website shows the result.

Trips: the website posts a route to /api/trip. MATLAB (ride_from_website.m) picks it up,
rides it in Simulink and streams the readings back, with how far it has got.

Run:  python -m uvicorn main:app --host 0.0.0.0 --port 8000

Set INGEST_KEY on a public server, so strangers cannot send fake readings.
"""
import hmac
import os
import time
from collections import deque
from datetime import datetime, timezone
from typing import Literal

from fastapi import Depends, FastAPI, Header, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

from thermal_ai import RISK_MODEL, ThermalAI, after_checkup, seconds_to_critical

INGEST_KEY = os.getenv("INGEST_KEY", "")
GAP_S = 5              # after a break this long, the AI starts a fresh window
Source = Literal["hardware", "matlab"]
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
    source: Source = "hardware"
    t: float | None = Field(default=None, allow_inf_nan=False)  # the sender's clock, seconds
    ride: str | None = Field(default=None, max_length=60)       # which simulated ride this is
    trip: int | None = None                                     # the trip being ridden, if any
    km: float | None = Field(default=None, ge=0, allow_inf_nan=False)    # distance ridden so far
    kmh: float | None = Field(default=None, ge=0, allow_inf_nan=False)   # speed now


class Batch(BaseModel):
    """Several readings at once: MATLAB sends 20 a second when a ride plays 20x faster."""
    readings: list[Reading] = Field(min_length=1, max_length=100)


class TripRequest(BaseModel):
    """A route picked on the website's map."""
    start: str = Field(max_length=80)
    end: str = Field(max_length=80)
    km: float = Field(gt=0, le=300, allow_inf_nan=False)
    speed: float = Field(ge=10, le=90, allow_inf_nan=False)       # km/h
    city: bool = True
    passenger: bool = False
    ambient: float = Field(default=30, ge=-20, le=55, allow_inf_nan=False)
    profile: list[tuple[float, float]] = Field(default=[], max_length=150)   # (km along the road, height m)


class Problem(BaseModel):
    """The sender is running but has no reading, for example when the sensors come loose."""
    source: Source = "hardware"
    message: str = Field(max_length=120)


app = FastAPI(title="VOLTRA server")
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

class Channel:
    """Everything the server remembers about one sender."""

    def __init__(self):
        self.ai = ThermalAI()
        self.latest: dict = {}
        self.samples: deque = deque(maxlen=600)
        self.clients: set[WebSocket] = set()
        self.last_reading = -1e9
        self.last_t: float | None = None
        self.charging_since: float | None = None
        self.problem = ""
        self.problem_at = -1e9

    def age(self):
        return round(time.monotonic() - self.last_reading, 1) if self.latest else None


channels: dict[str, Channel] = {"hardware": Channel(), "matlab": Channel()}


trip: dict = {}       # the newest trip: waiting, riding, done, empty (the battery ran out) or stopped
trip_count = 0


def check_key(x_api_key: str = Header(default="")):
    if INGEST_KEY and not hmac.compare_digest(x_api_key.encode(), INGEST_KEY.encode()):
        raise HTTPException(401, "Wrong or missing key")


def level(risk: float, temp: float) -> str:
    if risk >= 0.7 or temp >= 60:
        return "critical"
    return "warning" if risk >= 0.4 or temp >= 45 else "normal"


@app.post("/api/ingest", dependencies=[Depends(check_key)])
async def ingest(r: Reading):
    return await take(r)


@app.post("/api/ingest/batch", dependencies=[Depends(check_key)])
async def ingest_batch(b: Batch):
    """Scores each reading in order. Replies with the last one, and stop=true if the trip was stopped."""
    for r in b.readings:
        last = await take(r)
    return last


async def take(r: Reading):
    ch = channels[r.source]
    now = time.monotonic()
    restarted = r.t is not None and ch.last_t is not None and r.t < ch.last_t
    # A slow network can delay readings by more than GAP_S. If the ride's own clock
    # carries straight on (MATLAB sends t), it is the same ride: keep the AI's memory.
    same_ride = r.t is not None and ch.last_t is not None and 0 < r.t - ch.last_t <= GAP_S
    if (now - ch.last_reading > GAP_S and not same_ride) or restarted:
        ch.ai.reset()
        ch.charging_since = None
    ch.last_reading, ch.last_t, ch.problem_at = now, r.t, -1e9
    ch.charging_since = (ch.charging_since or now) if r.current < -0.5 else None

    risk, risk_source = ch.ai.score({
        "voltage_V": r.voltage, "current_A": r.current, "power_W": r.power,
        "cell_temperature_C": r.cell_temperature, "ambient_temperature_C": r.ambient_temperature,
        "temperature_gradient_C": r.temperature_gradient, "heat_generation_W": r.heat_generation,
    })
    if r.check:
        risk = after_checkup(risk, r.cell_temperature, r.temperature_gradient, r.check.verdict)
    left = seconds_to_critical(r.cell_temperature, r.temperature_gradient)
    ch.latest = {
        "source": r.source, "ride": r.ride, "t": r.t, "trip": r.trip, "km": r.km, "kmh": r.kmh,
        "soc": round(r.soc, 2), "voltage": round(r.voltage, 2), "current": round(r.current, 2),
        "power": round(r.power, 2), "temperature": round(r.cell_temperature, 2),
        "ambient_temperature": round(r.ambient_temperature, 2),
        "temperature_gradient": round(r.temperature_gradient, 4),
        "heat_generation": round(r.heat_generation, 3),
        "risk_probability": round(risk, 4), "risk_source": risk_source,
        "time_to_critical_min": None if left is None else round(left / 60, 2),
        "status": level(risk, r.cell_temperature),
        "charging": ch.charging_since is not None and now - ch.charging_since >= CHARGING_AFTER_S,
        "check": r.check.model_dump() if r.check else None,
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }
    if r.trip is not None and trip.get("id") == r.trip and trip["status"] == "waiting":
        trip["status"] = "riding"
    ch.samples.append(ch.latest)
    for ws in list(ch.clients):
        try:
            await ws.send_json(ch.latest)
        except Exception:
            ch.clients.discard(ws)
    return {**ch.latest, "stop": r.trip is not None and (trip.get("id") != r.trip or trip["status"] == "stopped")}


@app.post("/api/trip")
async def new_trip(t: TripRequest):
    """From the website. No key: anyone with the page can start a simulated ride."""
    global trip, trip_count
    trip_count += 1
    trip = {**t.model_dump(), "id": trip_count, "status": "waiting"}
    return trip


@app.get("/api/trip")
async def get_trip():
    return trip


@app.post("/api/trip/stop")
async def stop_trip():
    if trip and trip["status"] in ("waiting", "riding"):
        trip["status"] = "stopped"
    return trip


@app.post("/api/trip/done", dependencies=[Depends(check_key)])
async def trip_done(id: int, empty: bool = False):
    """From MATLAB, when the ride reaches the end, or the battery runs out first (empty)."""
    if trip.get("id") == id and trip["status"] in ("waiting", "riding"):
        trip["status"] = "empty" if empty else "done"
    return trip


@app.post("/api/problem", dependencies=[Depends(check_key)])
async def report_problem(p: Problem):
    ch = channels[p.source]
    ch.problem, ch.problem_at = p.message, time.monotonic()
    return {"ok": True}


@app.get("/")
@app.get("/health")
async def health():
    return {"ok": True, "has_readings": any(c.latest for c in channels.values()),
            "model": "fire-risk (retrained 12 Dec)" if RISK_MODEL else "healthy-ride (old)"}


@app.get("/api/latest")
@app.get("/live")
async def get_latest(source: Source = "hardware"):
    """The newest reading, or {} if there has never been one. age_s says how old it is."""
    ch = channels[source]
    reply = {**ch.latest, "age_s": ch.age()} if ch.latest else {}
    if time.monotonic() - ch.problem_at < GAP_S:
        reply["problem"] = ch.problem
    return reply


@app.get("/api/sources")
async def sources():
    """Which senders are sending right now."""
    return {name: ch.age() is not None and ch.age() < GAP_S for name, ch in channels.items()}


@app.get("/api/history")
async def history(source: Source = "hardware"):
    return {"samples": list(channels[source].samples)}


@app.websocket("/ws/live")
async def live(ws: WebSocket, source: Source = "hardware"):
    ch = channels[source]
    await ws.accept()
    ch.clients.add(ws)
    try:
        if ch.latest:
            await ws.send_json(ch.latest)
        while True:
            await ws.receive_text()
    except WebSocketDisconnect:
        pass
    finally:
        ch.clients.discard(ws)
