// EV battery monitor with check-up, for the ESP32.
//
// Same wiring and same readings as our first sketch. New parts:
//   GPIO26  relay 1: the load      GPIO27  relay 2: the fan
//   GPIO32  button to GND: start a check-up     GPIO33  buzzer (optional)
// Nothing breaks if a new part is missing.
//
// Arduino IDE: board "ESP32 Dev Module", libraries OneWire and DallasTemperature.
// Keep checkup.h in the same folder. Serial Monitor: 115200 baud, "Newline".

#include <SPI.h>
#include <OneWire.h>
#include <DallasTemperature.h>
#include <Preferences.h>
#include "checkup.h"

// ================= PINS =================
#define PIN_ONEWIRE    4
#define PIN_CS         5
#define PIN_SCK        18
#define PIN_MISO       19
#define PIN_MOSI       23
#define PIN_LED_EXT    25
#define PIN_LED_BOARD  2
#define PIN_RELAY_LOAD 26
#define PIN_RELAY_FAN  27
#define PIN_BUTTON     32
#define PIN_BUZZER     33
#define CH_CURRENT     0
#define CH_VPACK       1

// Most relay boards switch on when their pin is LOW. If yours works backwards, change to HIGH.
#define RELAY_ON  LOW
#define RELAY_OFF (RELAY_ON == LOW ? HIGH : LOW)

// ================= WHEN TO START A CHECK-UP =================
const float START_TEMP_C = 45.0;   // battery this hot
const float START_RATE   = 0.05;   // or heating this fast, degC per second
const int   REST_S       = 180;    // seconds between automatic check-ups

// ================= CALIBRATION (same as before) =================
const float VREF          = 3.30;   // measure the ESP32 3V3 pin and enter it
const float ACS_VCC       = 4.70;   // measure the ESP32 5V pin and enter it
const float ACS_SENS_BASE = 0.185;  // 5A module 0.185, 20A 0.100, 30A 0.066
const float ACS_SENS      = ACS_SENS_BASE * (ACS_VCC / 5.0);
const float ACS_DIV       = 1.5;    // (10k + 20k) / 20k
const float CURRENT_SIGN  = 1.0;
const float DEADBAND_A    = 0.05;
const float VPACK_DIV     = 6.0;    // (5 x 10k + 10k) / 10k
const float R_INTERNAL    = 0.32;   // pack resistance in ohm
const int   CELLS         = 4;

// ================= STATE =================
OneWire oneWire(PIN_ONEWIRE);
DallasTemperature sensors(&oneWire);
Preferences prefs;
Checkup checkup;

const char* LEVEL_NAME[3] = {"NORMAL", "WARNING", "CRITICAL"};

const int FILTER_N = 5;
struct MovingAvg {
  float buf[FILTER_N];
  int idx = 0, count = 0;
  float add(float x) {
    buf[idx] = x;
    idx = (idx + 1) % FILTER_N;
    if (count < FILTER_N) count++;
    float s = 0;
    for (int i = 0; i < count; i++) s += buf[i];
    return s / count;
  }
};
MovingAvg tempF[4], currentF, vpackF;

const int GRAD_WINDOW = 10;          // seconds
float cellHist[GRAD_WINDOW];
int histCount = 0, histIdx = 0;

float lastGood[4] = {25, 25, 25, 25};
int badCount[4]   = {0, 0, 0, 0};
float acsZeroV     = 2.35;
float vpackCal     = 1.00;
float currentScale = 1.00;
int alertLevel     = 0;
int sinceCheck     = 9999;           // seconds since the last check-up ended
bool autoCheck     = true;
bool csvMode       = false;
unsigned long lastTick = 0;

// ================= MCP3008 =================
int readMCP3008(uint8_t ch) {
  SPI.beginTransaction(SPISettings(1000000, MSBFIRST, SPI_MODE0));
  digitalWrite(PIN_CS, LOW);
  SPI.transfer(0x01);
  uint8_t hi = SPI.transfer(0x80 | (ch << 4));
  uint8_t lo = SPI.transfer(0x00);
  digitalWrite(PIN_CS, HIGH);
  SPI.endTransaction();
  return ((hi & 0x03) << 8) | lo;
}

float readChannelVolts(uint8_t ch, int samples = 32) {
  long sum = 0;
  for (int i = 0; i < samples; i++) sum += readMCP3008(ch);
  return (sum / (float)samples) / 1023.0 * VREF;
}

// ================= MEASUREMENTS =================
float readCurrentRaw(int samples = 32) {
  float vSensor = readChannelVolts(CH_CURRENT, samples) * ACS_DIV;
  return CURRENT_SIGN * (vSensor - acsZeroV) / ACS_SENS;
}

float readCurrentA() {
  float i = readCurrentRaw(32) * currentScale;
  return (fabsf(i) < DEADBAND_A) ? 0 : i;
}

float readPackVoltage() {
  return readChannelVolts(CH_VPACK) * VPACK_DIV * vpackCal;
}

void calibrateCurrentZero(bool save) {            // do this with NO current flowing
  acsZeroV = readChannelVolts(CH_CURRENT, 300) * ACS_DIV;
  if (save) prefs.putFloat("izero", acsZeroV);
  Serial.printf(">> ACS712 zero-current voltage: %.3f V%s\n", acsZeroV, save ? " (saved)" : "");
}

float updateGradient(float cellTemp) {            // degC per second over 10 s
  float grad = 0;
  if (histCount == GRAD_WINDOW) grad = (cellTemp - cellHist[histIdx]) / GRAD_WINDOW;
  cellHist[histIdx] = cellTemp;
  histIdx = (histIdx + 1) % GRAD_WINDOW;
  if (histCount < GRAD_WINDOW) histCount++;
  return grad;
}

// ================= RISK SCORE (0 to 1) =================
float ramp(float x, float lo, float hi) {
  return constrain((x - lo) / (hi - lo), 0.0f, 1.0f);
}

float computeRisk(float cellT, float grad, float vpack, float current, const char** why) {
  float best = 0, s;
  *why = "all normal";
  s = ramp(cellT, 35.0, 60.0);       if (s > best) { best = s; *why = "high cell temperature"; }
  s = ramp(grad, 0.03, 0.30);        if (s > best) { best = s; *why = "temperature rising fast"; }
  if (vpack > 5.0) {                                    // ignore voltage if pack not connected
    s = ramp(12.8 - vpack, 0.0, 0.8);  if (s > best) { best = s; *why = "pack voltage too low"; }
    s = ramp(vpack - 16.5, 0.0, 0.4);  if (s > best) { best = s; *why = "pack voltage too high"; }
  }
  s = ramp(fabsf(current), 6.0, 9.0);  if (s > best) { best = s; *why = "overcurrent"; }
  return best;
}

int levelFromRisk(float r) { return (r >= 0.70) ? 2 : (r >= 0.35) ? 1 : 0; }

// ================= OUTPUTS =================
void drivePins() {
  digitalWrite(PIN_RELAY_LOAD, checkup.loadOn() ? RELAY_ON : RELAY_OFF);
  digitalWrite(PIN_RELAY_FAN, checkup.fanOn() ? RELAY_ON : RELAY_OFF);

  bool fault = checkup.verdict == Checkup::CELL_FAULT;
  bool blink = (millis() / 250) % 2;
  int level = fault ? 2 : alertLevel;
  digitalWrite(PIN_LED_EXT, level == 2 ? blink : level == 1);
  digitalWrite(PIN_LED_BOARD, level == 2 && blink);
  digitalWrite(PIN_BUZZER, fault && blink);
}

void startCheckup(const char* reason) {
  if (checkup.running()) return;
  checkup.start();
  sinceCheck = 0;
  Serial.printf(">> Check-up started: %s\n", reason);
}

void printHelp() {
  Serial.println("\nCommands (send with line ending = Newline):");
  Serial.println("  c          start a battery check-up");
  Serial.println("  r          end the check-up and turn the load back on");
  Serial.println("  a          automatic check-ups on or off");
  Serial.println("  z          re-zero the current sensor (no current flowing!)");
  Serial.println("  v15.80     set pack voltage to your multimeter reading");
  Serial.println("  i0.62      set current to your multimeter reading (load running)");
  Serial.println("  m          switch between report mode and CSV mode");
  Serial.println("  h          show this help\n");
}

void printCsvHeader() {
  Serial.println("time_s,voltage_V,current_A,power_W,cell_temperature_C,ambient_temperature_C,"
                 "temperature_gradient_C,heat_generation_W,SOC_percent,risk,alert_level");
}

void handleSerial() {
  if (!Serial.available()) return;
  String s = Serial.readStringUntil('\n');
  s.trim();
  if (s.length() == 0) return;
  char c = tolower(s[0]);
  float val = s.substring(1).toFloat();

  if (c == 'c') {
    startCheckup("asked for");
  } else if (c == 'r') {
    checkup.reset();
    Serial.println(">> Load on");
  } else if (c == 'a') {
    autoCheck = !autoCheck;
    Serial.printf(">> Automatic check-ups %s\n", autoCheck ? "on" : "off");
  } else if (c == 'z') {
    calibrateCurrentZero(true);
  } else if (c == 'v') {
    float raw = readChannelVolts(CH_VPACK, 64) * VPACK_DIV;
    if (val > 5.0 && raw > 0.5) {
      vpackCal = val / raw;
      prefs.putFloat("vcal", vpackCal);
      Serial.printf(">> Voltage calibration set to %.4f (saved)\n", vpackCal);
    } else Serial.println(">> Need the pack connected and a reading above 5 V, e.g. v15.80");
  } else if (c == 'i') {
    float raw = readCurrentRaw(64);
    if (fabsf(val) > 0.1 && fabsf(raw) > 0.05) {
      currentScale = val / raw;
      prefs.putFloat("ical", currentScale);
      Serial.printf(">> Current calibration set to %.4f (saved)\n", currentScale);
    } else Serial.println(">> Need more than 0.1 A flowing, e.g. i0.62");
  } else if (c == 'm') {
    csvMode = !csvMode;
    if (csvMode) printCsvHeader();
  } else {
    printHelp();
  }
}

// ================= SETUP =================
void setup() {
  // Relays first, and off, so nothing runs while the ESP32 starts.
  pinMode(PIN_RELAY_LOAD, OUTPUT);  digitalWrite(PIN_RELAY_LOAD, RELAY_OFF);
  pinMode(PIN_RELAY_FAN, OUTPUT);   digitalWrite(PIN_RELAY_FAN, RELAY_OFF);
  pinMode(PIN_BUTTON, INPUT_PULLUP);
  pinMode(PIN_BUZZER, OUTPUT);
  pinMode(PIN_LED_EXT, OUTPUT);
  pinMode(PIN_LED_BOARD, OUTPUT);
  pinMode(PIN_CS, OUTPUT);
  digitalWrite(PIN_CS, HIGH);

  Serial.begin(115200);
  Serial.setTimeout(50);
  delay(500);
  SPI.begin(PIN_SCK, PIN_MISO, PIN_MOSI, PIN_CS);
  Serial.println("\n=== EV battery monitor with check-up ===");

  sensors.begin();
  sensors.setResolution(11);                       // 0.125 C steps, about 375 ms per read
  int found = sensors.getDeviceCount();
  Serial.printf("DS18B20 found: %d (expected 4)\n", found);
  DeviceAddress addr;
  for (int i = 0; i < found; i++) {
    if (sensors.getAddress(addr, i)) {
      Serial.printf("  Sensor %d: ", i);
      for (uint8_t b = 0; b < 8; b++) Serial.printf("%02X", addr[b]);
      Serial.println(i < 3 ? "  (pack)" : "  (ambient)");
    }
  }

  prefs.begin("evmon", false);
  vpackCal     = prefs.getFloat("vcal", 1.0);
  currentScale = prefs.getFloat("ical", 1.0);
  if (prefs.isKey("izero")) {
    acsZeroV = prefs.getFloat("izero");
    Serial.printf("Loaded saved zero-current voltage: %.3f V\n", acsZeroV);
  } else {
    calibrateCurrentZero(true);
  }
  printHelp();
}

// ================= LOOP =================
void loop() {
  handleSerial();
  drivePins();
  if (digitalRead(PIN_BUTTON) == LOW) startCheckup("button");

  if (millis() - lastTick < 1000) return;          // measure once per second
  lastTick = millis();

  // temperatures: index 0-2 on the pack, index 3 = ambient
  sensors.requestTemperatures();
  float t[4];
  bool sensorsOk = true;
  for (int k = 0; k < 4; k++) {
    float r = sensors.getTempCByIndex(k);
    bool bad = (r == DEVICE_DISCONNECTED_C) || (r == 85.0);
    if (bad) { r = lastGood[k]; if (badCount[k] < 100) badCount[k]++; }
    else     { lastGood[k] = r; badCount[k] = 0; }
    if (badCount[k] >= 3) sensorsOk = false;
    t[k] = tempF[k].add(r);
  }
  float cellT = fmaxf(t[0], fmaxf(t[1], t[2]));
  float ambT  = t[3];
  float grad  = updateGradient(cellT);

  float current = currentF.add(readCurrentA());
  float vpack   = vpackF.add(readPackVoltage());
  float power   = vpack * current;
  float heat    = current * current * R_INTERNAL;

  float cellV = (vpack + current * R_INTERNAL) / CELLS;   // add back the sag under load
  float soc = constrain((cellV - 3.0) / (4.2 - 3.0) * 100.0, 0.0f, 100.0f);
  if (vpack < 5.0) soc = 0;

  const char* why;
  float risk = computeRisk(cellT, grad, vpack, current, &why);
  alertLevel = levelFromRisk(risk);

  // The check-up
  bool hot = cellT >= START_TEMP_C || grad >= START_RATE;
  if (!checkup.running() && sinceCheck < 9999) sinceCheck++;
  if (autoCheck && hot && checkup.phase == Checkup::IDLE && sinceCheck >= REST_S) startCheckup("battery is hot or heating fast");
  checkup.update(cellT, ambT, current, sensorsOk);
  // A passed battery goes back to normal by itself. A failed one waits for the "r" command.
  if (checkup.phase == Checkup::DONE && checkup.verdict == Checkup::HARD_USE && sinceCheck >= REST_S) checkup.reset();
  drivePins();

  if (checkup.phase != Checkup::IDLE)
    Serial.printf("#check,%s,%d,%.4f,%.5f,%s\n", checkup.phaseName(), checkup.secondsLeft(),
                  checkup.heating, checkup.cooling, checkup.verdictName());

  if (csvMode) {
    Serial.printf("%lu,%.2f,%.3f,%.2f,%.2f,%.2f,%.4f,%.3f,%.1f,%.2f,%d\n",
                  millis() / 1000UL, vpack, current, power, cellT, ambT, grad, heat, soc, risk, alertLevel);
    return;
  }

  Serial.printf("\n======== %lu s ========\n", millis() / 1000UL);
  Serial.printf("Pack temps  : T1 %.2f  T2 %.2f  T3 %.2f  | Ambient %.2f C\n", t[0], t[1], t[2], ambT);
  Serial.printf("Hottest cell: %.2f C   Gradient: %.3f C/s\n", cellT, grad);
  Serial.printf("Voltage     : %.2f V   Current: %.3f A   Power: %.2f W\n", vpack, current, power);
  Serial.printf("Heat (I2R)  : %.3f W   SOC (approx): %.0f %%\n", heat, soc);
  Serial.printf("Risk score  : %.2f  ->  %s  (%s)\n", risk, LEVEL_NAME[alertLevel], why);
  Serial.printf("Load %s, fan %s\n", checkup.loadOn() ? "on" : "OFF", checkup.fanOn() ? "ON" : "off");
  if (vpack < 5.0) Serial.println("!! No battery voltage: the voltage alarm and the AI are not working");
  for (int k = 0; k < 4; k++)
    if (badCount[k] >= 3) Serial.printf("!! Sensor %d not responding - check its wiring\n", k + 1);
  if (alertLevel == 2) Serial.println("!!!!!!!! CRITICAL - CHECK THE BATTERY NOW !!!!!!!!");
}
