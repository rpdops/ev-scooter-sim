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
#include <esp_system.h>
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

// ================= CALIBRATION =================
// Set these by typing commands, not by editing: see printHelp(). They are saved on the ESP32.
const float ACS_VCC       = 4.60;   // measure the ESP32 VIN pin and enter it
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

float temps[4]   = {NAN, NAN, NAN, NAN};   // smoothed
int badCount[4]  = {3, 3, 3, 3};           // missed readings in a row. 3 = not answering
int deadSeconds  = 0;                      // how long every sensor has been silent
float vref         = 3.30;                 // the 3V3 pin, measured: "ref3.28"
int   acsAmps      = 20;                   // current sensor type: "acs5", "acs20" or "acs30"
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
  return (sum / (float)samples) / 1023.0 * vref;
}

// ================= MEASUREMENTS =================
float acsVoltsPerAmp() {
  float base = acsAmps == 5 ? 0.185 : acsAmps == 30 ? 0.066 : 0.100;
  return base * ACS_VCC / 5.0;
}

float readCurrentRaw(int samples = 32) {
  float vSensor = readChannelVolts(CH_CURRENT, samples) * ACS_DIV;
  return CURRENT_SIGN * (vSensor - acsZeroV) / acsVoltsPerAmp();
}

float readCurrentA() {
  float i = readCurrentRaw(32) * currentScale;
  return (fabsf(i) < DEADBAND_A) ? 0 : i;
}

float readPackVoltage() {
  return readChannelVolts(CH_VPACK) * VPACK_DIV * vpackCal;
}

// One cell's resting voltage -> charge. Same curve as matlab/scooter_params.m
float chargeFromVolts(float v) {
  const float volts[] = {3.00, 3.30, 3.42, 3.52, 3.58, 3.63, 3.69, 3.79, 3.89, 3.99, 4.08, 4.20};
  const float pct[]   = {0, 5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100};
  if (v <= volts[0]) return 0;
  for (int i = 1; i < 12; i++)
    if (v <= volts[i]) return pct[i-1] + (pct[i] - pct[i-1]) * (v - volts[i-1]) / (volts[i] - volts[i-1]);
  return 100;
}

void startTempSensors() {
  sensors.begin();
  sensors.setResolution(12);              // 0.06 C steps
  sensors.setWaitForConversion(false);    // a reading takes 750 ms: collect it next second instead
  sensors.requestTemperatures();
}

bool answering(int k) { return badCount[k] < 3; }

void readTemps() {                        // index 0-2 on the pack, index 3 = air
  bool any = false;
  for (int k = 0; k < 4; k++) {
    float r = sensors.getTempCByIndex(k);
    bool bad = r == DEVICE_DISCONNECTED_C || r == 85.0 || isnan(r);   // 85 = sensor just restarted
    if (bad) { if (badCount[k] < 100) badCount[k]++; }
    else     { temps[k] = tempF[k].add(r); badCount[k] = 0; }
    any = any || answering(k);
  }
  deadSeconds = any ? 0 : deadSeconds + 1;
  if (deadSeconds >= 5) { deadSeconds = 0; startTempSensors(); }      // all silent: try again
  else sensors.requestTemperatures();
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
  Serial.println("Set up in this order, once:");
  Serial.println("  reset      forget all settings");
  Serial.println("  ref3.28    the voltage you measure on the 3V3 pin");
  Serial.println("  acs20      the number on the current sensor chip: acs5, acs20 or acs30");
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
  s.toLowerCase();
  if (s.length() == 0) return;

  if (s.startsWith("ref")) {
    float v = s.substring(3).toFloat();
    if (v > 2.5 && v < 3.7) {
      vref = v;
      prefs.putFloat("vref", vref);
      Serial.printf(">> Reference set to %.3f V (saved). Now send z, then v15.80\n", vref);
    } else Serial.println(">> Measure the 3V3 pin and send it, e.g. ref3.28");
    return;
  }
  if (s == "reset") {
    prefs.clear();
    vref = 3.30; acsAmps = 20; vpackCal = currentScale = 1.0;
    calibrateCurrentZero(true);
    Serial.println(">> All settings cleared. Now send ref, acs, z and v");
    return;
  }
  if (s.startsWith("acs")) {
    int n = s.substring(3).toInt();
    if (n == 5 || n == 20 || n == 30) {
      acsAmps = n;
      prefs.putInt("acs", n);
      Serial.printf(">> Current sensor set to %d A (saved)\n", n);
    } else Serial.println(">> Send acs5, acs20 or acs30");
    return;
  }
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

  esp_reset_reason_t why = esp_reset_reason();
  if (why == ESP_RST_BROWNOUT) Serial.println("!! Restarted by a brownout: the ESP32's power dropped");
  startTempSensors();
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
  vref         = prefs.getFloat("vref", 3.30);
  acsAmps      = prefs.getInt("acs", 20);
  vpackCal     = prefs.getFloat("vcal", 1.0);
  currentScale = prefs.getFloat("ical", 1.0);
  if (prefs.isKey("izero")) {
    acsZeroV = prefs.getFloat("izero");
    Serial.printf("Loaded saved zero-current voltage: %.3f V\n", acsZeroV);
  } else {
    calibrateCurrentZero(true);
  }
  printHelp();
  lastTick = millis();          // give the temperature sensors a second to take their first reading
}

// ================= LOOP =================
void loop() {
  handleSerial();
  drivePins();
  if (digitalRead(PIN_BUTTON) == LOW) startCheckup("button");

  if (millis() - lastTick < 1000) return;          // measure once per second
  lastTick = millis();

  readTemps();
  bool packOk = false, sensorsOk = true;
  float cellT = -100;                               // the hottest pack sensor that is answering
  for (int k = 0; k < 4; k++) {
    if (!answering(k)) { sensorsOk = false; continue; }
    if (k < 3) { packOk = true; cellT = fmaxf(cellT, temps[k]); }
  }
  for (int k = 0; k < 3 && !packOk; k++)            // none: keep the last one, and say so below
    if (!isnan(temps[k])) cellT = fmaxf(cellT, temps[k]);
  if (cellT < -90) cellT = 25;
  float ambT = isnan(temps[3]) ? cellT : temps[3];
  // A sensor dropping out or coming back is not heating: start measuring the rate again.
  static int lastSet = 0;
  int set = answering(0) + 2 * answering(1) + 4 * answering(2);
  if (set != lastSet) { histCount = histIdx = 0; lastSet = set; }
  float grad = packOk ? updateGradient(cellT) : 0;

  float current = currentF.add(readCurrentA());
  float vpack   = vpackF.add(readPackVoltage());
  float power   = vpack * current;
  float heat    = current * current * R_INTERNAL;

  float cellV = (vpack + current * R_INTERNAL) / CELLS;   // add back the sag under load
  float soc = chargeFromVolts(cellV);
  if (vpack < 5.0) soc = 0;

  const char* why;
  float risk = computeRisk(cellT, grad, vpack, current, &why);
  alertLevel = levelFromRisk(risk);
  if (!packOk && alertLevel == 0) { alertLevel = 1; why = "temperature sensors not answering"; }

  // The check-up
  bool hot = packOk && (cellT >= START_TEMP_C || grad >= START_RATE);
  if (!checkup.running() && sinceCheck < 9999) sinceCheck++;
  if (autoCheck && hot && checkup.phase == Checkup::IDLE && sinceCheck >= REST_S) startCheckup("battery is hot or heating fast");
  checkup.update(cellT, ambT, current, sensorsOk);
  // A passed battery goes back to normal by itself. A failed one waits for the "r" command.
  if (checkup.phase == Checkup::DONE && checkup.verdict == Checkup::HARD_USE && sinceCheck >= REST_S) checkup.reset();
  drivePins();

  if (checkup.phase != Checkup::IDLE)
    Serial.printf("#check,%s,%d,%.4f,%.5f,%s\n", checkup.phaseName(), checkup.secondsLeft(),
                  checkup.heating, checkup.cooling, checkup.verdictName());

  // No temperature means no reading: never let an old number look like a live one.
  if (!packOk) Serial.println("#fault,all");
  else for (int k = 0; k < 4; k++) if (!answering(k)) Serial.printf("#fault,%d\n", k + 1);

  if (csvMode) {
    if (packOk) Serial.printf("%lu,%.2f,%.3f,%.2f,%.2f,%.2f,%.4f,%.3f,%.1f,%.2f,%d\n",
                  millis() / 1000UL, vpack, current, power, cellT, ambT, grad, heat, soc, risk, alertLevel);
    return;
  }

  Serial.printf("\n======== %lu s ========\n", millis() / 1000UL);
  Serial.printf("Pack temps  : T1 %.2f  T2 %.2f  T3 %.2f  | Ambient %.2f C\n", temps[0], temps[1], temps[2], ambT);
  Serial.printf("Hottest cell: %.2f C   Gradient: %.3f C/s\n", cellT, grad);
  Serial.printf("Voltage     : %.2f V   Current: %.3f A   Power: %.2f W\n", vpack, current, power);
  Serial.printf("Heat (I2R)  : %.3f W   SOC (approx): %.0f %%\n", heat, soc);
  Serial.printf("Risk score  : %.2f  ->  %s  (%s)\n", risk, LEVEL_NAME[alertLevel], why);
  Serial.printf("Load %s, fan %s\n", checkup.loadOn() ? "on" : "OFF", checkup.fanOn() ? "ON" : "off");
  if (vpack < 5.0) Serial.println("!! No battery voltage: the voltage alarm and the AI are not working");
  for (int k = 0; k < 4; k++)
    if (!answering(k)) Serial.printf("!! Sensor %d not responding - check its wiring\n", k + 1);
  if (alertLevel == 2) Serial.println("!!!!!!!! CRITICAL - CHECK THE BATTERY NOW !!!!!!!!");
}
