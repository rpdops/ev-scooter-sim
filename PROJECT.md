# The whole project, explained

**AI-Based EV Safety & Range Intelligence System**

Minor project, Group 36, IIIT Naya Raipur. Supervisor: Dr. Bipin Mandi. Due 14 December 2026.

This is for the team. It explains what we built, how we got here, what is left, and how to present it. Everything is as of 11 December 2026. For install commands only, see [README.md](README.md).

| | |
|---|---|
| Website (our main demo) | https://ev-scooter-sim.vercel.app |
| Server | https://voltra-server.onrender.com/health |
| Flutter app, as a website | https://rpdops.github.io/ev-scooter-sim/ |
| Code | https://github.com/rpdops/ev-scooter-sim |

**Contents**

1. [The project in one minute](#1-the-project-in-one-minute)
2. [How it came about](#2-how-it-came-about)
3. [How the parts fit together](#3-how-the-parts-fit-together)
4. [Each part explained](#4-each-part-explained)
5. [Results](#5-results)
6. [What is done and what is left](#6-what-is-done-and-what-is-left)
7. [Demo day](#7-demo-day)
8. [Questions sir may ask](#8-questions-sir-may-ask)
9. [What we must not claim](#9-what-we-must-not-claim)
10. [Words to know](#10-words-to-know)
11. [What is new about our project](#11-what-is-new-about-our-project)

---

## 1. The project in one minute

**The problem.** A normal battery alarm waits for a fixed temperature, such as 60 °C. By then a damaged cell may be heating too fast to stop. Riders also don't trust the range number on the dashboard.

**Our idea.** Watch *how fast* the battery heats up, not only how hot it is. A cell that climbs from 32 to 37 °C for no good reason is a warning sign, even though 37 °C is a safe temperature.

**What we built.** Sensors on a small battery pack send readings to a server. An AI there compares them with how a healthy battery behaves, and a website shows the risk live. The website also estimates range and predicts the rider's path from GPS.

**What is new.** When our system is worried, it doesn't only sound an alarm. It **tests the battery**: it switches the load off, then a fan on, and works out *why* the battery is hot. See [section 11](#11-what-is-new-about-our-project).

**Our main result.** In simulated battery faults, the AI typically warned **232 seconds before 60 °C** (shortest 135 s). On rides that heat up slowly, it warned a median of 48 seconds before the fixed 45 °C limit. It now reacts to all 8 conditions, not only to faults.

---

## 2. How it came about

### The idea

We compared four ideas: this one, predictive cell balancing, shared EV charging and parking, and a Raspberry Pi + FPGA accelerator. We chose this one because it covers two real EV problems with one set of sensors, and because it can be shown live.

### Timeline

| When (2026) | What happened |
|---|---|
| By August | Downloaded the Kaggle battery dataset. First Simulink model, for range only. |
| October | First working version, called "EV Guard": an early server, an app and MATLAB streaming. |
| Autumn | Circuit design in Proteus and Cirkit Designer, then the real breadboard with the ESP32. |
| By 3 December | The Flutter app, now called VOLTRA, was on GitHub. |
| 10 December | Laptop with the MATLAB files had died, so the simulation was rebuilt from scratch as an electric scooter. Same day: new website, AI models connected, new server. |
| 11 December | Server and website online and connected. The battery check-up designed, simulated and coded. The real battery read correctly for the first time, about 15.5 V. |

### The decisions that shaped it

**From a car to a scooter.** The first simulation was a 1,200 kg car driving a tiny 4-cell battery. That gave 16,009 °C, so the power was divided by 100 to make it look right. The new model is a real scooter with a 224-cell pack. Our 4 cells are simply 4 of those 224, so there is no made-up number.

**From real data to simulated data.** The Kaggle dataset labels some rows as faults, but the sensor readings in those rows look normal, so an AI cannot learn faults from them. We also cannot safely set fire to real cells. So we simulate faults in MATLAB instead.

**From Raspberry Pi to a laptop.** The plan was to run the AI on a Raspberry Pi. Ours did not work, so the ESP32 now connects to a laptop by USB.

**From the original AI weights to retrained ones.** The thermal model arrived without its scaler, the numbers that convert raw readings into what the model expects. Without it, normal scooter rides looked critical. We kept the same Bi-LSTM design and retrained it on our scooter rides.

**From watching to testing.** The AI alone gave false warnings on hard rides. So we added the check-up, which tests the battery before calling it damaged.

**From one app to two.** The Flutter app came first and still works. The website was added because anyone can open it from a link, with nothing to install.

### What we proposed and what we have

| Proposed | Today |
|---|---|
| Temperature and current sensors on an ESP32 | Built. Temperature and battery voltage work. Current is not tested with a load yet. |
| AI that warns before a fire | Working, tested on simulated faults only |
| Second AI for range | **Changed.** Range comes from physics equations, not AI. |
| Map-based route planner | **Done.** Search real places, get the road route and its hills, and see if the charge is enough at your speed. Then press Start ride: MATLAB (`ride_from_website`, or `scooter_live`, which also plays a condition between trips) rides that road, with its hills, in Simulink at 20×, and the map and battery update live. A saved ride can stand in for MATLAB. The hardware is not used for trips: it runs on a fixed power supply, so its charge never falls. |
| App with a live risk gauge | Done, as a website and a Flutter app |
| Data from our own hardware | **Not yet.** The battery can be read now. Next is recording it through the website. |
| *(not proposed)* | **Added:** the battery check-up. Works in simulation. The rig is not built yet. |

Say this openly if asked. Both changes have a reason: we had no real ride data to train a range AI, and the path tracker was the second model our team built.

---

## 3. How the parts fit together

```
  REAL BATTERY                             SIMULATION
  4 cells + sensors                        MATLAB scooter model
        |                                        |
      ESP32                                      |
        | USB cable                              |
  Laptop: esp32_bridge.py            stream_to_website.m
        |                                        |
        +-------------------+--------------------+
                            | one reading every second
                            v
                   SERVER + THERMAL AI
                  "How risky is this?"
                            |
                            v
                   WEBSITE (VOLTRA)
            risk, temperature, range, alerts

  PHONE GPS --> PATH TRACKER AI (inside the website) --> map


  THE CHECK-UP (runs on the ESP32)

  AI worried, or button pressed
        |
        v
  load off 60 s  -->  fan on 60 s  -->  result sent to the server
```

Both sources send the same kind of reading, so the server and website do not care whether the battery is real or simulated. That is also our backup: if the hardware fails, MATLAB can feed the same website. They use separate channels, so both can run at once and the website switches between them.

The website can also play saved simulated rides with no server at all.

Every reading has the same seven values for the AI: voltage, current, power, cell temperature, air temperature, rate of rise, and heat made. Battery charge (%) is sent too, but only for display.

---

## 4. Each part explained

### 4.1 Simulation (`matlab/`)

Answers "what would a scooter battery do on this ride?", in three steps:

1. **Road.** Speed, hills, air drag and tyres decide how much power the scooter needs.
2. **Battery.** That power decides the current, voltage and charge.
3. **Heat.** Current through the cell's resistance makes heat (I²R). Air takes some away. What is left raises the temperature.

| | |
|---|---|
| Scooter + rider | 200 kg |
| Battery | 224 cells (14 in series × 16 in parallel), about 3.98 kWh, laid out like an Ola S1 Pro |
| Each ride | 10 minutes, one reading per second |
| City ride energy use | 30.3 Wh/km, or about 131 km on a full battery |

It exists twice, as a MATLAB script and as a Simulink model. Both give the same answers on all 8 rides.

**The 8 rides**

| Ride | Hottest | What it shows |
|---|---|---|
| City ride | 27 °C | Normal riding |
| Full battery, downhill | 30 °C | Braking energy with nowhere to go |
| Almost empty, climbing | 34 °C | Low voltage |
| Fast cruise | 37 °C | 70 km/h on a 34 °C day |
| Worn pack, hard climb | 40 °C | An old battery makes more heat |
| Long climb in 42 °C heat | 50 °C | Hot, but not a fault |
| Sun-parked, worn pack | 63 °C | Slow overheating with blocked airflow |
| **Internal short** | **77 °C** | **The main demo: one cell fails at 4 minutes** |

### 4.2 Hardware (`hardware/`)

| Part | Job |
|---|---|
| ESP32 | Reads the sensors and sends values over USB |
| 4 × DS18B20 | Temperature: three on the cells, one for the air |
| ACS712 | Current |
| MCP3008 | Turns the current and voltage signals into numbers |
| Voltage divider | Cuts the 16.8 V pack to a safe voltage for the MCP3008 |
| 4 cells + BMS | The battery and its protection board |
| LED | Lights on a warning, blinks on critical |

Still to add, for the check-up:

| Part | Job |
|---|---|
| 2-channel relay | Switches the load and the fan |
| Small fan | Cools the pack in step 2 |
| Button, buzzer | Start the check-up by hand, sound the alarm. Both optional. |

`esp32_bridge.py` runs on the laptop, passes each reading to the server, and saves a copy in `data/hardware/`.

**Working since 11 December:** all four temperature sensors, and battery voltage, which matches the multimeter at about 15.5 V.

**Still to check:**
- **Power.** The ESP32 still restarts from low power (twice in 4 minutes on 12 December). After each restart, voltage and current read too high for a while. Temperature stays correct, so the alarm still works. Try another USB cable and port, then the ESP32 without the current sensor.
- **Current.** It reads about 0.1 A with nothing connected, and has not been tested with a real load.
- **The sensor type.** Read the number on the ACS712 chip (05B, 20A or 30A). The wrong setting makes the current wrong.

If all the temperature sensors come loose, the website says so. It never shows an old reading as a live one.

> **Safety: sir should check the BMS wiring before the battery is connected again.** Some wiring steps in our old notes list the BMS wires in reverse order, which is dangerous. The temperature sensors are safe to run without it.

### 4.3 Thermal AI (`model/` trains it, `server/` runs it)

**How it thinks.** It reads the last 30 seconds of readings and answers one question: **how close will this battery get to danger in the next 2 minutes?** Danger means overheating (45 °C warning, 60 °C critical) or a cell voltage outside 3.3 to 4.2 V (deep discharge, overcharge).

- **Design:** Bi-LSTM with attention. "Bi" means it reads the 30 seconds forwards and backwards. "Attention" means it decides which seconds matter most. A small layer on top turns that into the risk, 0 to 100%.
- **Trained on:** 700 simulated rides from MATLAB (`make_risk_data.m`) covering every condition: 15 to 46 °C days, sun-parked packs, worn cells, blocked cooling, long climbs and downhills, 3% to 100% charge, and cell faults that start at a random time. Each ride twice: as MATLAB sends it, and with the real sensors' noise. The answer it learns comes from the simulation itself: the worst temperature and voltage of the next 2 minutes.
- **Tested on:** 150 more rides it never saw, and the 8 condition rides, which were kept out of training.
- **Needs:** 30 seconds of readings before its first answer. The meter shows the average of the last 5 seconds, so it moves smoothly.

**Why we changed it (12 December).** The first version was an *autoencoder* trained on healthy rides only: it warned when readings looked unlike a healthy ride. It caught cell faults well, but a worn pack, a 42 °C day, blocked cooling or a nearly empty battery looked "healthy enough" to it, so the meter stayed green until the fixed 45 °C limit. It also jumped for a few seconds at the start of every ride. The new version learns the risk directly, so the meter moves for all 8 conditions. Train it with `python model/train_risk.py`. The old one is still in `model/train.py`.

**The risk score, 0 to 100%**

| Score | Level | When |
|---|---|---|
| Below 40% | Normal | Looks healthy |
| 40% and up | Warning | The AI expects 45 °C or a voltage limit within 2 minutes, **or** 45 °C now, **or** heating at 0.10 °C per second |
| 70% and up | Critical | 60 °C, **or** the AI expects 60 °C and the cell is above 50 °C, **or** the check-up found a damaged cell |

The AI alone cannot set off the critical alarm. It also needs real heat or a failed check-up, so one strange reading cannot cause panic. The fixed limits still work if the AI misses something.

**It needs battery voltage.** Below 5 V it assumes no battery is connected and uses only the fixed limits. The battery now reads about 15.5 V, so the AI can run on the real hardware.

### 4.4 Battery check-up (`hardware/ev_monitor/`)

The new part of the project. When the battery looks wrong, the ESP32 runs a two-minute test.

| Step | What it does | What it learns |
|---|---|---|
| 1. Load off, 60 s | A relay disconnects the load | Still heating? Then **a cell is damaged**. |
| 2. Fan on, 60 s | A second relay starts a fan | Not cooling? Then **the cooling is blocked**. |

If it stops heating and cools down, it was only **hard riding**.

- The rider is warned straight away. The test never delays the alarm.
- The result overrules the AI, but never the fixed limits. At 60 °C the alarm is always critical.
- If a sensor fails or the load doesn't switch off, it says "unsure" instead of guessing.
- The test runs on the ESP32 itself, so it works without internet.
- **On our test rig, start it with the button or by typing `c`.** It starts by itself only when the AI warns, and the AI needs battery voltage, which the rig doesn't have.
- Build plan and wiring: [hardware/CHECKUP.md](hardware/CHECKUP.md).

### 4.5 Path tracker AI (inside the website)

Phone GPS jumps around by a few metres. This model takes the last 20 positions, works out where you really are, and predicts the next 10 seconds. It is a GRU, a simpler relative of the LSTM.

It was accurate only below about 25 km/h. We fixed that by shrinking faster movement before the model sees it and enlarging the answer afterwards.

It runs on the phone itself, so the GPS position is never sent to our server.

### 4.6 Server (`server/`)

A small FastAPI program. It receives each reading, runs the AI, and gives the result to the website. Hardware and MATLAB each have their own channel, with their own copy of the AI. A secret key (`INGEST_KEY`) stops strangers from sending fake readings.

It replaces the October server, which had no trained model with it. If a newer team server turns up, we can compare them after the demo.

### 4.7 Website (`web/`)

| Tab | What it does |
|---|---|
| Home | Charge, fire risk, temperature, rate of rise, time to 60 °C, live charts, battery check-up |
| Trip | Pick From and To on a real map. It shows the road distance, hills, charge on arrival, and the fastest speed that still makes it. "Start ride" sends the trip to MATLAB, which rides it 20× faster; the scooter moves along the map with the live battery. |
| History | Past alerts, and all 11 simulated rides to replay |
| Settings | Server address, sound, units |

The switch at the top chooses where the readings come from:

| Choice | What it shows |
|---|---|
| **4S pack** | Our real 4-cell battery on the bench, through the ESP32 |
| **Ola S1 Pro** | Our MATLAB Simulink model of the scooter, running now |
| **Saved rides** | Simulated rides stored in the website. Needs no server. |

A green dot means readings are coming in right now.

### 4.8 Flutter app (`app/`)

Built by Vineet Agrawal, with the same purpose. It is published through GitHub and opens in demo mode. It has not been tested with the new server yet.

---

## 5. Results

### The fire-risk AI (retrained 12 December)

Tested on 150 simulated rides it had never seen, each as MATLAB sends it and with sensor noise (300 tests). Numbers in `model/test_results.json`.

| | Result |
|---|---|
| Average difference from the true risk | 4.8 points (out of 100) |
| Risky rides warned | 145 of 148 |
| Typical warning before 60 °C | **232 s** (shortest 135 s) |
| Warned before the fixed 45 °C limit | 57 of 107 rides, typically 48 s earlier |
| False warnings on calm rides | 17 of 152 |

- **False warnings:** of the calm rides as MATLAB sends them, 9 of 76 got a warning. Six of those came close to the warning line on their own (true risk 18 to 39%). Three had no reason.
- "Risky" means the simulation reaches 45 °C or a voltage limit. "Calm" means it never does.

**The 8 condition rides** (never trained on):

| Condition | Peak | AI warning | AI critical |
|---|---|---|---|
| City ride, 27 °C | 27 °C | none | none |
| Fast cruise, 34 °C | 37 °C | none (rises to 10%) | none |
| Worn pack, hard climb | 40 °C | none (rises to 34%) | none |
| Long climb in 42 °C heat | 50 °C | 169 s | none |
| Sun-parked, worn, blocked | 63 °C | from the start | 423 s |
| Internal short | 77 °C | 280 s | 423 s |
| Almost empty, climbing | 34 °C | 349 s | none |
| Full battery, downhill | 30 °C | 36 s | none |

The first AI (healthy rides only) gave warnings on just the internal short and the sun-parked pack, and on the second only because of the fixed 45 °C limit.

### The first AI against simpler alarms (before retraining)

Tested on 120 simulated rides: 60 healthy and 60 with a fault. It caught all 60 faults with no false alarms, typically 192 s before 60 °C, against 119 s for an alarm at 0.10 °C/s and 166 s at 0.05 °C/s.

### A weakness we found, and how the check-up fixes it

This was measured with the first AI. Its 60 healthy test rides were ordinary ones. We then tried 200 *hard* rides with no fault, with worn packs and blocked cooling on steep hills. **The AI warned on 52 of them.**

So we added the check-up, and tested it on 400 simulated rides:

| What was really wrong | Rides | AI warned | Check-up said "cell fault" |
|---|---|---|---|
| Growing cell fault | 100 | 100 | **100** |
| Small steady cell fault (0.5 to 3 W) | 100 | 59 | **59** |
| Hard riding, worn pack | 100 | 31 | **0** |
| Blocked cooling | 100 | 21 | **0** |

- Every fault the AI noticed was confirmed, and all 52 false warnings were cleared.
- **The AI missed 41 of the 100 small faults.** The check-up cannot help there, because it only starts after a warning.
- Of the 21 blocked rides, it named the blockage in only 4. The other 17 were not hot enough to tell, so it said "no cell fault".
- All of this is simulated. Run it again with `hardware/test/test_checkup.py`.

### The internal short, second by second

| Time | Temperature | What happens |
|---|---|---|
| 240 s | 32 °C | The fault begins |
| **280 s** | **33 °C** | **The AI warns** |
| 330 s | 37 °C | The 0.10 °C/s alarm fires |
| 392 s | 45 °C | The 45 °C warning fires |
| 486 s | 60 °C | A normal fixed alarm would only fire now |

The AI warns **206 seconds before 60 °C**. Our fixed 0.10 °C/s alarm gives 156 seconds. It goes critical at 423 s (50 °C).

### Path tracker

In simulated tests at 50 km/h, the 10-second prediction was about 6 m off on straight roads. In turns it was 30 m off, against 57 m for assuming the rider keeps going straight.

### The full chain

These chain tests were run with the first AI. A fake ESP32 (a program that behaves like the real one) sent the internal-short ride through the bridge, server and website. The website showed "Live", and the AI warned at 33 °C. The check-up then started by itself, found the damaged cell, and the alarm went critical at 37 °C instead of 60 °C.

We then ran hardware (still the fake ESP32) and MATLAB at the same time. The website switched between them without mixing them up:

- **MATLAB:** the Simulink model ran live, and the AI warned at 272 s, the same as before.
- **Hardware:** 10 minutes of idle readings with realistic sensor noise gave no false alarms. Warming the sensor by 3 °C, like a finger would, made the AI warn within about 10 seconds.

**The real ESP32 has not been tested with it yet.**

---

## 6. What is done and what is left

### Done

- [x] Scooter simulation in MATLAB and Simulink, with all 8 rides
- [x] Breadboard circuit, with working temperature sensors and battery voltage
- [x] MATLAB streams live to the website, on its own channel (tested online on 12 December)
- [x] Thermal AI retrained and tested
- [x] Path tracker in the website
- [x] New server, online at https://voltra-server.onrender.com
- [x] Battery check-up: simulated, coded, and shown on the website
- [x] USB bridge, tested with a fake ESP32
- [x] Website online on Vercel, connected to the server on Render
- [x] Flutter app online on GitHub Pages

### Left: must do before the 14th

| # | Task | Who | Time |
|---|---|---|---|
| 1 | Upload the new ESP32 code and do the finger test. **It has never been compiled for a real ESP32, so do this first.** | Hardware team | 30 min |
| 2 | Run the bridge, so the website goes live | Hardware team, with Rudra | 30 min |
| 3 | Build the check-up rig and do the 15 runs | Hardware team | 4 h |
| 4 | Leave the ESP32 running for 10 minutes with no restarts, then test current with a real load, with sir | Hardware team + sir | 1 h |
| 5 | Try the live route outdoors on a real phone | Anyone | 10 min |
| 6 | Update the slides (see below) | Everyone | 2 h |
| 7 | Record a backup video of the full demo | Rudra | 20 min |
| 8 | Rehearse twice | Everyone | 1 h |

Steps for 1 and 3 are in [hardware/CHECKUP.md](hardware/CHECKUP.md), and for 2 in [README.md](README.md). **Task 3 matters most**, because it turns our new idea into measured results. Task 4 can fail and we still have a demo. **Freeze the code on the 13th.**

**Old slides to replace**

| Old slide says | Now |
|---|---|
| 1,200 kg vehicle, 2 kWh, range 24.45 km | 200 kg scooter, 3.98 kWh, about 131 km |
| Power divided by 100 | 4 of the scooter's 224 cells |
| Simulink matches within 0.7% | Simulink and MATLAB give the same results |
| AI outputs risk and time-to-critical (BCE + MSE loss) | AI rebuilds the last 30 seconds; its error becomes the risk. Time to 60 °C comes from the rate of rise. |
| Accuracy "pending" | The table in section 5 |
| *(new slide)* | The check-up: the sentence in section 11 and `figures/4_checkup.png` |

### Left: good to have

- [ ] Calibrate voltage and current against a multimeter (ESP32 commands `v15.80`, `i0.62`, `z`)
- [ ] Record healthy data from the real battery, and test the AI on it
- [ ] Connect the Flutter app to the new server
- [ ] Ask what speeds the path tracker was trained on

### Left: future work

- Range AI trained on real rides
- Trip planning to a destination, with hills from a map
- AI on the ESP32 or a Raspberry Pi, so it works without internet

---

## 7. Demo day

### The evening before

1. Open the website on the demo laptop, in Chrome, **on the college Wi-Fi**. On 11 December it would not open on one of our networks (see "If something breaks").
2. Save the backup video on that laptop.
3. If using hardware, run it once from start to finish.

### Ten minutes before

1. Open the Render server address. The free server sleeps when unused and can take about a minute to wake.
2. Plug in the ESP32. **Close the Arduino Serial Monitor**, because only one program can use the USB port.
3. Start the bridge: `python hardware/esp32_bridge.py --online`
4. Open MATLAB in the `matlab` folder, and type `scooter_live('short', 225)` without pressing Enter.
5. Leave it running after step 3. It plays the condition, and for step 9 it rides the trip as soon as Start ride is pressed. No second command.

### What to show (about 6 minutes)

| Step | Do this | Say this |
|---|---|---|
| 1 | Click **4S pack** at the top | "This is our real battery, live." |
| 2 | Touch a temperature sensor for 20 s | "It's under 35 °C, but the AI already noticed it heating too fast." |
| 3 | Click **Ola S1 Pro**, then press Enter in MATLAB | "We can't burn a real battery, so this is our Simulink model failing, live. Same server, same AI." It warns after about 55 s. |
| 4 | Click **Saved rides** | "Now the new part: how we find out why a battery is hot." |
| 5 | Scroll down and click **Cell fault**. Wait 10 s. | "The AI is worried, but the battery is at only 33 °C. So is it really broken? Let's ask it." |
| 6 | The check-up runs, then the red alert at about 22 s | "We switched the load off and it kept heating. A healthy battery can't do that. One cell is damaged." |
| 7 | Close the alert and click **Hard riding**. Wait 30 s. | "This one is hotter, 41 °C. Our AI keeps it below warning, and the check-up (started by hand here) confirms it cools down: just hard riding. A normal temperature alarm gets these two backwards." |
| 8 | Show the check-up rig, if it is built | "And here is the same test on our hardware." |
| 9 | Click **Ola S1 Pro**, then Trip > pick From and To > **Start ride** | "MATLAB is the scooter now. It rides this real road, with these hills, 20× faster, and the battery is live from Simulink. Our second AI cleans the GPS and predicts the next 10 seconds." |

The saved rides play at 5× speed, so say that too.

### If something breaks

| Problem | Do this |
|---|---|
| Hardware won't connect | Start at step 3. The story is the same. |
| MATLAB won't connect | Skip step 3. The saved rides came from the same model. |
| Render is slow or down | Run the server on the laptop, and set the site's server to `http://localhost:8000` |
| Website won't open, but other sites do | The network is probably blocking `vercel.app`. Use a phone hotspot. |
| Hotspot doesn't help either | Run the site on the laptop: `cd web`, then `npm install` and `npm run dev`. Open `http://localhost:5173/?server=https://voltra-server.onrender.com` |
| No internet | Play the backup video |

---

## 8. Questions sir may ask

**Why simulated data?**
We cannot safely make real cells catch fire, and the public dataset's fault labels do not match its sensor readings. A simulation lets us create faults where we know the exact second they begin.

**Then how do you know it works on a real battery?**
We don't yet. We have shown that the method works in simulation, and started building the hardware to test it. Collecting real data is the next step. *(Update this after the 15 check-up runs.)*

**A simple 0.05 °C/s alarm does nearly as well. Why use AI?**
Yes, it is 26 seconds behind. But someone has to choose that 0.05 by hand, and it looks at one number. The AI learned normal behaviour by itself and looks at seven readings together. On a real battery, the best limit is not known in advance.

**What is new here?**
The check-up. Other systems watch and raise an alarm. Ours runs a test to find the cause. We searched papers and patents and did not find another that does this. See section 11.

**Does your AI give false alarms?**
Yes, on hard rides: 52 of 200 with no fault. That is why we added the check-up. In simulation it cleared all 52.

**Does it catch every fault?**
No. It missed 41 of 100 small, steady faults. The fixed 45 °C and 60 °C limits are the backup for those.

**You can't cut the power on a moving scooter.**
Correct, and we don't. The rider is warned first, and the test is meant for when the scooter has stopped. Our bench rig has no rider.

**Why not just use the check-up and skip the AI?**
Something has to decide when to test. Cutting the power every few minutes for no reason would be useless.

**Couldn't you calculate the expected heat from the current instead?**
Yes, and a Panasonic patent does something like that. But you must know the cell's resistance, which changes as it ages. With the load off there is no current, so we don't need it.

**Why keep the 60 °C limit?**
Slow overheating can pass 60 °C without ever heating quickly. Our sun-parked ride does exactly that. The two alarms cover different dangers.

**Why a Bi-LSTM?**
Heating is a pattern over time, and an LSTM remembers sequences. Reading both ways works because we always have the full last 30 seconds. We have not compared it with other AI models.

**Where do the simulation's numbers come from?**
The pack layout is from a published Ola S1 Pro teardown. Weight, drag, cell resistance and cooling are our estimates, marked "assumed" in `matlab/scooter_params.m`.

**How did you model the fault?**
As extra heat in one cell that ramps up, with different strengths and start times. It is a simplified short circuit. It does not model the chemistry of a fire.

**Is the range prediction AI?**
No. It uses physics: rolling, air drag, hills, stop-and-go, and lights. Training an AI needs real ride data, which we don't have yet.

**Is this screen real or simulated?**
The switch at the top says which. **4S pack** is the real battery. **Ola S1 Pro** (our MATLAB model) and **Saved rides** are simulated. All three use the same AI.

**Can this go on a real scooter?**
Not yet. It is a proof of concept. A real one needs more sensors, proper insulation, a board that runs without a laptop, and safety testing.

---

## 9. What we must not claim

- **"It prevents fires."** It gives an earlier warning in simulation.
- **"100% accurate."** It caught 60 of 60 *simulated* faults.
- **"The AI is tested on our battery."** The sensors read it correctly, but the AI has not run on it yet. *(Update this once it has.)*
- **"AI range prediction."** Range is physics.
- **"These are readings from an Ola S1 Pro."** The switch says Ola S1 Pro, but it is our MATLAB model: only the pack layout comes from a published teardown. We have no link with Ola.
- **"No false alarms ever."** None in 60 ordinary rides, but the AI warned on 52 of 200 hard rides that had no fault. The check-up cleared all 52.
- **"Nobody has ever done this."** Say "we did not find it in our search".

---

## 10. Words to know

| Word | Meaning |
|---|---|
| **dT/dt** | How fast temperature rises, in °C per second |
| **Thermal runaway** | A cell heats itself faster than it can cool, and may catch fire |
| **Internal short** | Damage inside a cell that lets current leak and make heat |
| **Check-up** | Our test: load off, then fan on, to find out why the battery is hot |
| **Load** | Whatever uses the battery's power: a motor, or on our rig, a heater |
| **Relay** | A switch the ESP32 can turn on and off |
| **BMS** | Battery Management System: the board that protects the cells |
| **SOC** | State of charge: battery percentage |
| **4S, 14S16P** | S is cells in series (more voltage). P is cells in parallel (more capacity). |
| **I²R** | Heat made when current flows through resistance |
| **ESP32** | The small computer that reads our sensors |
| **LSTM / GRU** | AI models made for data that comes in sequence |
| **Autoencoder** | An AI that learns to copy normal data, so it copies abnormal data badly |
| **Scaler** | Numbers that convert raw readings into the range an AI expects |
| **API** | How programs talk to each other, here the website and the server |
| **Simulink** | MATLAB's tool for building models out of blocks |

---

## 11. What is new about our project

**One sentence for the slide:** *Other systems ask "how hot is the battery?" Ours asks "why is it hot?", by testing it.*

### The idea

Doctors don't decide from a thermometer alone. They run a test. Our system does the same with a battery, using two relays and a fan.

The surprising part: **the damaged battery in our demo is at 33 °C when the AI warns, and the healthy one is at 41 °C.** A temperature alarm would pick the wrong one. The chart is `figures/4_checkup.png`.

### What others have done

| Who | What they did | How ours differs |
|---|---|---|
| [An ESP32 system in the IJRPR journal](https://ijrpr.com/uploads/V7ISSUE10/IJRPR71391.pdf) | Temperature, gas and flame sensors with a small AI | Watches only |
| [NIST, USA (2024)](https://nist.gov/news-events/news/2024/11/ai-can-hear-when-lithium-battery-about-catch-fire) | AI that hears a cell venting before it burns | Watches only, and later, once the cell is venting |
| [Makita patent (2010)](https://patents.google.com/patent/US20100085008A1/en) | Treats a sharp temperature rise after use as a fault | **The closest.** It watches after normal use. It does not switch the load off to test. |
| [Panasonic patent](https://patents.google.com/patent/CN101765940B/en) | Compares the temperature with a calculated one | Calculates instead of testing |

So the physics is **not** new: people know a battery that heats at rest is faulty. What we did not find is a system that **switches the load off on purpose as a test, then uses a fan, and names one of three causes.**

### How to say it honestly

- Say: "In our search of papers and patents, we did not find another system that does this."
- Don't say: "This has never been done before." We searched for one day, could not read every patent in full, and are not patent lawyers.
- For a research paper, we would need the 15 bench runs and a proper literature review.

---

## Where everything is

| Folder | What is in it |
|---|---|
| `matlab/` | The simulation |
| `data/` | The 8 rides and 3 check-up rides, as CSV files |
| `figures/` | Charts for the slides |
| `model/` | AI training and test results |
| `server/` | The server and the trained AI |
| `hardware/` | ESP32 code, the check-up, and the ESP32 to server script |
| `web/` | The website |
| `app/` | The Flutter app |
