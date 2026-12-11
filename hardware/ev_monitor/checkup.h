// The battery check-up: tests a hot battery instead of only watching it.
//
//   Step 1 (60 s): load off. A healthy battery stops heating. A damaged cell does not.
//   Step 2 (60 s): fan on.   If the battery still does not cool, the cooling is blocked.
//
// Plain C++ with no Arduino code, so hardware/test can run the same file on a computer.
// Call update() once a second.
#pragma once
#include <math.h>

class Checkup {
 public:
  enum Phase { IDLE, LOAD_OFF, FAN_ON, DONE };
  enum Verdict { NONE, CELL_FAULT, HARD_USE, BLOCKED, UNSURE };

  static const int SETTLE = 30;          // s. Heat inside the cell keeps reaching the sensor for a while
  static const int WATCH = 30;           // s. Then measure for this long
  static const int STEP = SETTLE + WATCH;

  // Limits from the simulated test (hardware/test). Re-tune them on the real rig.
  static constexpr float FAULT_RATE = 0.012f;   // degC/s. Heating faster than this with no load is a fault
  static constexpr float COOL_RATE = 0.0004f;   // Share of the extra heat lost each second with the fan on
  static constexpr float WARM = 5.0f;           // degC above the air. Below this, cooling tells us nothing
  static constexpr float LOAD_A = 0.3f;         // A. More than this means the load did not switch off
  static constexpr float LIMIT_C = 60.0f;

  Phase phase = IDLE;
  Verdict verdict = NONE;
  float heating = NAN;    // step 1 result, degC/s
  float cooling = NAN;    // step 2 result, share of extra heat lost per second

  void start() { phase = LOAD_OFF; verdict = NONE; second = 0; heating = cooling = NAN; amps = air = 0; }
  void reset() { phase = IDLE; verdict = NONE; heating = cooling = NAN; }
  bool running() const { return phase == LOAD_OFF || phase == FAN_ON; }
  int secondsLeft() const { return running() ? STEP - second : 0; }

  // The load only comes back once the battery has passed.
  bool loadOn() const { return phase == IDLE || (phase == DONE && verdict == HARD_USE); }
  bool fanOn() const { return phase == FAN_ON || phase == DONE; }

  // sensorsOk: false if a temperature sensor has stopped answering.
  void update(float cell, float airNow, float ampsNow, bool sensorsOk = true) {
    if (!running()) return;
    if (!sensorsOk) return finish(UNSURE);
    if (cell >= LIMIT_C) return finish(CELL_FAULT);     // too hot to keep testing: assume the worst
    if (second >= SETTLE) {
      int i = second - SETTLE;
      temp[i] = cell;
      air += airNow / WATCH;
      amps += fabsf(ampsNow) / WATCH;
    }
    if (++second < STEP) return;

    float rate = slope();
    if (phase == LOAD_OFF) {
      heating = rate;
      if (amps > LOAD_A) return finish(UNSURE);         // the load never switched off, so the test is void
      if (rate > FAULT_RATE) return finish(CELL_FAULT);
      phase = FAN_ON; second = 0; air = amps = 0;
      return;
    }
    float extra = temp[WATCH - 1] - air;
    if (rate > FAULT_RATE) return finish(CELL_FAULT);
    if (extra < WARM) { cooling = NAN; return finish(HARD_USE); }
    cooling = -rate / extra;
    finish(cooling > COOL_RATE ? HARD_USE : BLOCKED);
  }

  const char* phaseName() const {
    static const char* n[] = {"idle", "load_off", "fan_on", "done"};
    return n[phase];
  }
  const char* verdictName() const {
    static const char* n[] = {"none", "cell_fault", "hard_use", "blocked", "unsure"};
    return n[verdict];
  }

 private:
  int second = 0;
  float temp[WATCH];
  float air = 0, amps = 0;

  void finish(Verdict v) { verdict = v; phase = DONE; }

  float slope() const {            // straight-line fit, degC per second
    float mx = (WATCH - 1) / 2.0f, my = 0, top = 0, bottom = 0;
    for (int i = 0; i < WATCH; i++) my += temp[i] / WATCH;
    for (int i = 0; i < WATCH; i++) { top += (i - mx) * (temp[i] - my); bottom += (i - mx) * (i - mx); }
    return top / bottom;
  }
};
