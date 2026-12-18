# EV Safety and Range Intelligence

Live monitoring for an electric scooter's battery: a simulation, a hardware link and an app that runs as a website.

New here? [PROJECT.md](PROJECT.md) explains the whole project.

| Folder | What is in it |
|---|---|
| `matlab/` | MATLAB and Simulink model of the scooter battery |
| `data/` | The simulated rides, as CSVs |
| `figures/` | Charts |
| `model/` | Trains and tests the two AI models (PyTorch) |
| `server/` | Receives readings, runs the thermal AI, feeds the website |
| `hardware/` | ESP32 code, the battery check-up and the script that sends readings to the server |
| `web/` | The VOLTRA website (React), for Vercel |
| `app/` | The VOLTRA app (Flutter), built by Vineet Agrawal |

## Website on Vercel

Import this repo at vercel.com/new and set **Root Directory** to `web`. Every push then updates the site.

- It opens with a simulated ride from the MATLAB model. After changing the simulation, run `npm run rides` in `web/`, then `python model/score_rides.py` to add the AI's scores.
- To connect the hardware for everyone, add `VITE_SERVER_URL` (an https address) under Settings > Environment Variables and redeploy. To connect it once, use Settings in the site or add `?server=https://your-server` to the link.

## Put the server online

1. Sign in at [render.com](https://render.com) with GitHub. Choose **New > Blueprint** and pick this repo. Render reads `render.yaml` and sets everything up.
2. Open the new service. Copy its `https://...onrender.com` address, and `INGEST_KEY` from its Environment page.
3. On Vercel, set `VITE_SERVER_URL` to that address and redeploy.
4. Send it readings: see "Show it live" below.

Keep the key private: anyone who has it can send fake readings. The free server sleeps when nobody uses it, so open its address a minute before a demo.

## Show it live

The switch at the top of the website has three choices. A green dot means readings are coming in.

| Choice | Where the readings come from |
|---|---|
| **4S pack** | Our real 4-cell battery on the bench, through the ESP32 |
| **Ola S1 Pro** | Our MATLAB Simulink model of the scooter, running now. The pack is laid out like an Ola S1 Pro; weight, drag and cooling are our estimates. |
| **Saved rides** | Stored in the website. Needs no server. |

Hardware and MATLAB both go through the server and the same AI. They can run at the same time, on different laptops.

**4S pack.** Plug in the ESP32, close the Arduino Serial Monitor, then:

    python -m pip install pyserial
    python hardware/esp32_bridge.py --online

**Ola S1 Pro (MATLAB).** In MATLAB, from the `matlab` folder:

    stream_to_website                 % a menu of the 8 conditions: type 1-8
    stream_to_website('short', 225)   % a cell fails: the AI warns about 55 seconds in
    ride_from_website                 % MATLAB becomes the scooter for the Trip page
    scooter_live('short', 225)        % both in one: plays a condition, rides a trip when Start is pressed

Both ask for the server key. It is `INGEST_KEY`, on the Environment page of the Render service. On a Mac, type `python3` instead of `python`.

## Flutter app on GitHub Pages

GitHub builds and publishes the app whenever `app/` changes. With no server address it opens in demo mode, marked "Demo".

- To connect it for everyone: add a repository variable called `SERVER_URL` (Settings > Secrets and variables > Actions > Variables), then run the "Publish website" action again. The address must start with `https`.
- To connect it once: add `?server=https://your-server` to the end of the website link.

## Without internet

The server can run on the laptop instead:

    cd server
    python -m pip install -r requirements.txt
    python -m uvicorn main:app --host 0.0.0.0 --port 8000

Then run `python hardware/esp32_bridge.py` without `--online`. For MATLAB, first run `setenv('EV_SERVER', 'http://127.0.0.1:8000')`. Set the website's server address to `http://localhost:8000` in Settings.

Every hardware reading is also saved in `data/hardware/`.

## Battery check-up

When the battery looks wrong, the ESP32 switches the load off and then a fan on, to find out why it is hot. [hardware/CHECKUP.md](hardware/CHECKUP.md) has the wiring and test plan.

## Simulation

Needs MATLAB R2026b and Simulink. No extra toolboxes.

In MATLAB, from the `matlab` folder:

| Command | What it does |
|---|---|
| `run_all` | Makes the 8 ride CSVs in `data/` |
| `make_checkup_rides` | Makes the 3 check-up rides and their chart |
| `make_figures` | Draws the charts in `figures/` |
| `load_scenario(7); open_system('scooter_model')` | Opens ride 7 in Simulink, then press Run |
| `check_model` | Checks that Simulink and the script agree |
| `build_scooter_model` | Rebuilds the Simulink model from code |
| `stream_to_website('short', 225)` | Runs Simulink and shows it on the website, from 225 s |
| `ride_from_website` | Waits for a trip from the website's Trip page, rides that road in Simulink 20× faster, and streams it back. The charge carries over between trips |
| `scooter_live('short', 225)` | Both in one command. Plays a condition in real time and loops it. When Start ride is pressed on the Trip page, that same battery (charge, heat, air, cooling, worn cells, fault) rides the road at 20×. At a warning the rider slows to 25 km/h; at critical the scooter pulls over, stays parked 2 minutes and the trip ends. Then it goes back to the condition. When it slows down it also works out what the planned speed would have done. The Trip map shows all of it: a speedometer, how far the cell is from 60 °C, that what-if, and markers where it slowed and pulled over |

## How it works

1. **Scooter and road:** speed, slope and air drag give the battery power needed.
2. **Battery pack:** 14S16P, 224 cells, about 3.98 kWh. Power gives current, voltage and charge.
3. **Cell heat:** heat made minus heat lost gives temperature and its rate of rise (dT/dt).

The CSVs show 4 of the 224 cells, to match the 4S1P bench pack. `current_A` is for one cell and `cell_temperature_C` is the hottest cell.

## The AI models

**Fire-risk model (Bi-LSTM with attention).** It reads the last 30 seconds and gives the risk, 0 to 100%, of overheating or a cell voltage limit in the next 2 minutes. It learned from 700 MATLAB rides covering every condition (hot days, worn packs, blocked cooling, climbs, downhills, empty and full packs, cell faults). On 150 rides it had not seen:

| | Result |
|---|---|
| Risky rides warned | 145 of 148 |
| Median warning before 60 °C | 232 s (shortest 135 s) |
| False warnings on calm rides | 17 of 152 |

To retrain: run `make_risk_data` in MATLAB, then `python model/train_risk.py` (about 2 minutes), then `python model/score_rides.py` for the website's saved rides. The first version, trained on healthy rides only, is still in `model/train.py`. It stayed green on most of the 8 conditions.

**Path tracker (GRU).** It takes 20 GPS positions, cleans up the last one and predicts the next 10 seconds. It runs in the browser, under Trip > Start ride, on the simulated scooter's position with phone-like GPS wobble added. No real location is used.

## Limits

- The AI is trained and tested on simulated rides. It has not been tested on the real battery.
- On 200 hard rides with no fault, the AI warned on 52. The battery check-up cleared all 52.
- The battery check-up has not been tested on real hardware yet.
- The path tracker works best on straight roads. In simulated tests at 50 km/h it was about 6 m off after 10 s on straights and 30 m off in turns.
- Mass, drag, efficiency, cell resistance and cooling are estimates. They are marked "assumed" in `scooter_params.m`.
- The internal short is an assumed heat ramp, so warning times are simulated and not measured.
- The model does not cover what happens inside a cell during a fire.

# Photos Of Project
<img width="2000" height="1120" alt="3" src="https://github.com/user-attachments/assets/53e4bda3-2fcc-4cd9-bf1c-9546845d6de4" />
<img width="2000" height="1120" alt="2" src="https://github.com/user-attachments/assets/d2fae055-895b-467f-ac87-51d491413c2b" />
<img width="2000" height="1120" alt="1" src="https://github.com/user-attachments/assets/89bb5242-e9ca-4981-9780-16049a0549ea" />
<img width="2000" height="1120" alt="6" src="https://github.com/user-attachments/assets/ce16eafb-48a7-43d0-81d3-917153df5f18" />
<img width="2000" height="1120" alt="5" src="https://github.com/user-attachments/assets/4515ef9f-e200-43f8-8922-71cdf78ff282" />
<img width="2000" height="1120" alt="4" src="https://github.com/user-attachments/assets/684262a0-2e2a-477a-94fd-c2268b142988" />
