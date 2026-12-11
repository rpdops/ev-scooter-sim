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
4. Start the hardware: `python hardware/esp32_bridge.py --server https://... --key YOUR_KEY`

Keep the key private: anyone who has it can send fake readings. The free server sleeps when nobody uses it, so open its address a minute before a demo.

## Flutter app on GitHub Pages

GitHub builds and publishes the app whenever `app/` changes. With no server address it opens in demo mode, marked "Demo".

- To connect it for everyone: add a repository variable called `SERVER_URL` (Settings > Secrets and variables > Actions > Variables), then run the "Publish website" action again. The address must start with `https`.
- To connect it once: add `?server=https://your-server` to the end of the website link.

## Live hardware

Everything on one laptop. Start the server:

    cd server
    python -m pip install -r requirements.txt
    python -m uvicorn main:app --host 0.0.0.0 --port 8000

Plug in the ESP32, close the Arduino Serial Monitor, and in a second terminal run:

    python -m pip install pyserial
    python hardware/esp32_bridge.py

Then set the website's server address to `http://localhost:8000` in Settings.

Add `--server https://your-server --key YOUR_KEY` if the server is online. Every reading is also saved in `data/hardware/`.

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
| `replay_csv('condition_high_temperature_gradient', 230)` | Streams a ride to the backend, starting at 230 s |

For `replay_csv`, start the server first. If it is not on this laptop, run `setenv('EV_SERVER', 'https://...')` and `setenv('EV_KEY', '...')` in MATLAB.

## How it works

1. **Scooter and road:** speed, slope and air drag give the battery power needed.
2. **Battery pack:** 14S16P, 224 cells, about 3.98 kWh. Power gives current, voltage and charge.
3. **Cell heat:** heat made minus heat lost gives temperature and its rate of rise (dT/dt).

The CSVs show 4 of the 224 cells, to match the 4S1P bench pack. `current_A` is for one cell and `cell_temperature_C` is the hottest cell.

## The AI models

**Thermal model (Bi-LSTM with attention).** It learns what a healthy battery looks like from 150 simulated rides. It then rebuilds the last 30 seconds of readings, and when it rebuilds them badly, something is wrong. On 120 simulated rides it had not seen (60 with a fault, of which 53 reached 60 °C):

| | AI | Rule: 0.10 °C/s | Rule: 0.05 °C/s |
|---|---|---|---|
| Faults caught | 60 of 60 | 60 of 60 | 60 of 60 |
| False alarms | 0 of 60 | 0 of 60 | 0 of 60 |
| Median warning before 60 °C | 192 s | 119 s | 166 s |
| Shortest warning | 120 s | 4 s | 112 s |

In one fault ride the AI alarmed before the fault began. To retrain: run `make_training_data` in MATLAB, then `python model/train.py 60`.

**Path tracker (GRU).** It takes 20 GPS positions, cleans up the last one and predicts the next 10 seconds. It runs in the browser, under Trip > Live route. GPS positions are not sent to the server.

## Limits

- The AI is trained and tested on simulated rides. It has not been tested on the real battery.
- On 200 hard rides with no fault, the AI warned on 52. The battery check-up cleared all 52.
- The battery check-up has not been tested on real hardware yet.
- The path tracker works best on straight roads. In simulated tests at 50 km/h it was about 6 m off after 10 s on straights and 30 m off in turns.
- Mass, drag, efficiency, cell resistance and cooling are estimates. They are marked "assumed" in `scooter_params.m`.
- The internal short is an assumed heat ramp, so warning times are simulated and not measured.
- The model does not cover what happens inside a cell during a fire.
