"""Draws the report's figures (IEEE column sizes, PNG at 300 dpi + PDF) into figures/report/.

Every risk curve comes from the same fire-risk AI the server runs (server/thermal_ai.py),
fed one reading per second exactly as MATLAB streams it.

    python model/report_figures.py                       # all figures
    python model/report_figures.py data/hardware/x.csv   # also plot a 4S pack log

Needs numpy, pandas, matplotlib, torch (for the training labels in thermal_model.py).
"""
import sys
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "server"))
sys.path.insert(0, str(ROOT / "model"))
from thermal_ai import FEATURES, ThermalAI  # noqa: E402
from thermal_model import target  # noqa: E402

DATA, OUT = ROOT / "data", ROOT / "figures" / "report"
OUT.mkdir(parents=True, exist_ok=True)
ONE, TWO = 3.5, 7.16              # IEEE single and double column widths, inches
WARN, CRIT = 0.4, 0.7
INK, GREY, ACCENT, RED = "#222222", "#8a8a8a", "#1f5fbf", "#c0392b"

plt.rcParams.update({
    "font.family": "serif", "font.serif": ["Times New Roman", "Times", "DejaVu Serif"],
    "font.size": 8, "axes.titlesize": 8, "axes.labelsize": 8, "legend.fontsize": 7,
    "xtick.labelsize": 7, "ytick.labelsize": 7, "axes.spines.top": False, "axes.spines.right": False,
    "axes.linewidth": 0.6, "lines.linewidth": 1.1, "savefig.dpi": 300, "savefig.bbox": "tight",
})

CONDITIONS = [  # (file, label) in the report's order
    ("normal_ideal_zone", "1. City ride"),
    ("overvoltage_regen", "2. Full battery, downhill"),
    ("undervoltage_discharge", "3. Almost empty, climbing"),
    ("active_cooling_zone", "4. Fast cruise"),
    ("throttling_stress_zone", "5. Long climb, 42 °C"),
    ("critical_threshold", "6. Sun-parked, worn, blocked"),
    ("high_temperature_gradient", "7. Internal short"),
    ("high_heat_generation", "8. Worn pack, hard climb"),
]


def save(fig, name):
    fig.savefig(OUT / f"{name}.png")
    fig.savefig(OUT / f"{name}.pdf")
    plt.close(fig)
    print("wrote", OUT / f"{name}.png")


def stream(ride):
    """The server's risk for each second of a ride, as MATLAB streams it."""
    ai = ThermalAI()
    return np.array([ai.score({k: float(r[k]) for k in FEATURES})[0] for _, r in ride[FEATURES].iterrows()])


def first(mask, hold=1):
    """First second where mask holds for `hold` seconds in a row, else None."""
    run = 0
    for i, m in enumerate(mask):
        run = run + 1 if m else 0
        if run >= hold:
            return i - hold + 1
    return None


def truth(ride):
    return target(ride.cell_temperature_C.to_numpy(), ride.voltage_V.to_numpy() / 4)


def guide_lines(ax):
    ax.axhline(WARN, color=GREY, lw=0.6, ls="--")
    ax.axhline(CRIT, color=GREY, lw=0.6, ls=":")


def fig_risk_conditions():
    fig, axes = plt.subplots(2, 4, figsize=(TWO, 3.1), sharex=True, sharey=True)
    for ax, (name, label) in zip(axes.flat, CONDITIONS):
        ride = pd.read_csv(DATA / f"condition_{name}.csv")
        t = ride.time_s.to_numpy()
        ax.plot(t, truth(ride), color=GREY, lw=0.9, label="True risk (next 120 s)")
        ax.plot(t, stream(ride), color=ACCENT, label="AI risk (server)")
        guide_lines(ax)
        ax.set_title(label, loc="left")
        ax.set_ylim(-0.02, 1.02)
        ax.set_xlim(0, 600)
        ax.set_xticks([0, 200, 400, 600])
    for ax in axes[1]:
        ax.set_xlabel("Time (s)")
    for ax in axes[:, 0]:
        ax.set_ylabel("Risk")
    axes[0, 0].legend(loc="upper left", frameon=False, handlelength=1.4)
    fig.text(0.995, 0.005, "dashed: warning 0.4, dotted: critical 0.7", ha="right", va="bottom", fontsize=6.5, color=GREY)
    fig.tight_layout(h_pad=0.6, w_pad=0.4)
    save(fig, "fig_risk_8_conditions")


def fig_temperature_conditions():
    fig, ax = plt.subplots(figsize=(ONE, 2.4))
    for name, label in CONDITIONS:
        ride = pd.read_csv(DATA / f"condition_{name}.csv")
        bold = name == "high_temperature_gradient"
        ax.plot(ride.time_s, ride.cell_temperature_C, color=RED if bold else GREY, lw=1.3 if bold else 0.8)
        ax.annotate(label.split(". ")[0], (600, ride.cell_temperature_C.iloc[-1]), xytext=(3, 0),
                    textcoords="offset points", va="center", fontsize=6.5, color=RED if bold else INK)
    ax.axhline(45, color=GREY, lw=0.6, ls="--")
    ax.axhline(60, color=GREY, lw=0.6, ls=":")
    ax.set_xlim(0, 600)
    ax.set_xlabel("Time (s)")
    ax.set_ylabel("Hottest cell (°C)")
    save(fig, "fig_temperature_8_conditions")


def fig_internal_short():
    ride = pd.read_csv(DATA / "condition_high_temperature_gradient.csv")
    t, T = ride.time_s.to_numpy(), ride.cell_temperature_C.to_numpy()
    risk = stream(ride)
    marks = [
        ("Fault starts", 240),
        ("AI warning", first(risk >= WARN)),
        ("dT/dt ≥ 0.10 °C/s", first(ride.temperature_gradient_C.to_numpy() >= 0.10)),
        ("45 °C rule", first(T >= 45)),
        ("AI critical", first(risk >= CRIT)),
        ("60 °C", first(T >= 60)),
    ]
    fig, (a1, a2) = plt.subplots(2, 1, figsize=(ONE, 3.3), sharex=True, gridspec_kw={"height_ratios": [1.3, 1]})
    a1.plot(t, T, color=INK)
    a2.plot(t, risk, color=ACCENT)
    guide_lines(a2)
    for name, s in marks:
        if s is None:
            continue
        c = ACCENT if name.startswith("AI") else GREY
        for ax in (a1, a2):
            ax.axvline(s, color=c, lw=0.6, ls="-" if name.startswith("AI") else "--")
        a1.text(s - 2, 0.98, f"{name}: {s} s, {T[s]:.0f} °C", transform=a1.get_xaxis_transform(),
                rotation=90, ha="right", va="top", fontsize=5.8, color=c)
    a1.set_ylabel("Hottest cell (°C)")
    a2.set_ylabel("Risk")
    a2.set_xlabel("Time (s)")
    a2.set_ylim(-0.02, 1.02)
    a1.set_xlim(150, 600)
    save(fig, "fig_internal_short_timeline")


def fig_sensitivity():
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(TWO, 2.3), sharey=True)
    for amb, shade in zip([36, 40, 42, 44], [0.35, 0.55, 0.75, 1.0]):
        ride = pd.read_csv(DATA / "whatif" / f"heat_amb{amb}.csv")
        r = stream(ride)
        a1.plot(ride.time_s, r, color=ACCENT, alpha=shade, label=f"{amb} °C air")
        w = first(r >= WARN)
        if w is not None:
            a1.plot(w, r[w], "o", ms=3, color=ACCENT, alpha=shade)
    for start, shade in zip([120, 240, 360], [1.0, 0.7, 0.4]):
        ride = pd.read_csv(DATA / "whatif" / f"short_at{start}.csv")
        r = stream(ride)
        a2.plot(ride.time_s, r, color=RED, alpha=shade, label=f"short at {start} s")
        a2.axvline(start, color=RED, alpha=shade, lw=0.5, ls="--")
        w = first(r >= WARN)
        if w is not None:
            a2.plot(w, r[w], "o", ms=3, color=RED, alpha=shade)
    for ax, title in ((a1, "(a) Long climb, air temperature varied"), (a2, "(b) Internal short, start time varied")):
        guide_lines(ax)
        ax.set_title(title, loc="left")
        ax.set_xlabel("Time (s)")
        ax.set_xlim(0, 600)
        ax.legend(frameon=False, loc="upper left")
    a1.set_ylabel("AI risk")
    a1.set_ylim(-0.02, 1.02)
    fig.tight_layout(w_pad=0.8)
    save(fig, "fig_sensitivity")


def fig_lead_time():
    """Test rides that reach 60 C: how long before 60 C each alarm fires."""
    rides = pd.read_csv(DATA / "training" / "risk_test.csv")
    lead = {"AI system (0.4)": [], "dT/dt ≥ 0.10 °C/s": [], "45 °C rule": []}
    for _, ride in rides.groupby("ride"):
        T = ride.cell_temperature_C.to_numpy()
        t60 = first(T >= 60)
        if t60 is None:
            continue
        risk = stream(ride)
        for name, s in (("AI system (0.4)", first(risk >= WARN, 5)),
                        ("dT/dt ≥ 0.10 °C/s", first(ride.temperature_gradient_C.to_numpy() >= 0.10)),
                        ("45 °C rule", first(T >= 45))):
            lead[name].append(t60 - s if s is not None and s <= t60 else None)
    missed = {n: sum(v is None for v in lead[n]) for n in lead}
    rides_n = len(lead["45 °C rule"])
    lead = {n: [v for v in lead[n] if v is not None] for n in lead}
    names = list(lead)
    fig, ax = plt.subplots(figsize=(ONE, 2.2))
    box = ax.boxplot([lead[n] for n in names], orientation="horizontal", widths=0.5, patch_artist=True,
                     medianprops={"color": INK}, flierprops={"markersize": 2})
    for patch, c in zip(box["boxes"], [ACCENT, GREY, GREY]):
        patch.set_facecolor(c)
        patch.set_alpha(0.35)
    for i, n in enumerate(names):
        ax.annotate(f"median {np.median(lead[n]):.0f} s", (np.median(lead[n]), i + 1.33), ha="center", fontsize=6.5)
    ax.set_yticks(range(1, len(names) + 1), [f"{n}\n(missed {missed[n]})" if missed[n] else n for n in names])
    ax.set_xlabel("Warning time before the cell reaches 60 °C (s)")
    ax.set_title(f"{rides_n} unseen test rides that reach 60 °C", loc="left")
    save(fig, "fig_lead_time_test_set")
    for n in names:
        print(f"  {n}: median {np.median(lead[n]):.0f} s, min {min(lead[n])} s, warned {len(lead[n])}, missed {missed[n]}")


def fig_hardware(path):
    log = pd.read_csv(path)
    log = log[log.voltage_V > 5].reset_index(drop=True)
    if log.empty:
        print("no battery readings in", path)
        return
    x = np.arange(len(log))
    fig, (a1, a2) = plt.subplots(2, 1, figsize=(ONE, 2.8), sharex=True)
    a1.plot(x, log.cell_temperature_C, color=RED, label="Cells")
    a1.plot(x, log.ambient_temperature_C, color=GREY, label="Air")
    a1.set_ylabel("Temperature (°C)")
    a1.legend(frameon=False)
    a2.plot(x, log.voltage_V, color=ACCENT)
    a2.set_ylabel("Pack voltage (V)")
    a2.set_xlabel("Reading (1 per second)")
    save(fig, "fig_hardware_4s_pack")


if __name__ == "__main__":
    fig_temperature_conditions()
    fig_risk_conditions()
    fig_internal_short()
    fig_sensitivity()
    if (DATA / "training" / "risk_test.csv").exists():
        fig_lead_time()
    else:
        print("skipped the lead-time figure: run matlab/make_risk_data.m first")
    for p in sys.argv[1:]:
        fig_hardware(p)
