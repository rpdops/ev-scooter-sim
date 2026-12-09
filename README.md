# EV Safety and Range Intelligence

Live monitoring for an electric scooter's battery: a simulation, a hardware link and an app that runs as a website.

| Folder | What is in it |
|---|---|
| `matlab/` | MATLAB and Simulink model of the scooter battery |
| `data/` | The 8 simulated rides, as CSVs |
| `figures/` | Charts |
| `hardware/` | Script that sends ESP32 readings to the server |
| `web/` | The VOLTRA website (React), for Vercel |
| `app/` | The VOLTRA app (Flutter), built by Vineet Agrawal |

## Website on Vercel

Import this repo at vercel.com/new and set **Root Directory** to `web`. Every push then updates the site.

- It opens with a simulated ride from the MATLAB model. After changing the simulation, run `npm run rides` in `web/`.
- To connect the hardware for everyone, add `VITE_SERVER_URL` (an https address) under Settings > Environment Variables and redeploy. To connect it once, use Settings in the site or add `?server=https://your-server` to the link.

## Flutter app on GitHub Pages

GitHub builds and publishes the app whenever `app/` changes. With no server address it opens in demo mode, marked "Demo".

- To connect it for everyone: add a repository variable called `SERVER_URL` (Settings > Secrets and variables > Actions > Variables), then run the "Publish website" action again. The address must start with `https`.
- To connect it once: add `?server=https://your-server` to the end of the website link.

## Live hardware

Plug in the ESP32, close the Arduino Serial Monitor and start the server. Then:

    python -m pip install pyserial
    python hardware/esp32_bridge.py

Add `--server https://your-server` if the server is not on the same laptop. Every reading is also saved in `data/hardware/`.

## Simulation

Needs MATLAB R2026b and Simulink. No extra toolboxes.

In MATLAB, from the `matlab` folder:

| Command | What it does |
|---|---|
| `run_all` | Makes the 8 ride CSVs in `data/` |
| `make_figures` | Draws the charts in `figures/` |
| `load_scenario(7); open_system('scooter_model')` | Opens ride 7 in Simulink, then press Run |
| `check_model` | Checks that Simulink and the script agree |
| `build_scooter_model` | Rebuilds the Simulink model from code |
| `replay_csv('condition_high_temperature_gradient', 230)` | Streams a ride to the backend, starting at 230 s |

Start the backend first, from its `server` folder:

    SIMULATE=0 python3 -m uvicorn main:app --host 0.0.0.0 --port 8000

If it runs on another laptop, first run `setenv('EV_SERVER', 'http://192.168.x.x:8000')` in MATLAB.

## How it works

1. **Scooter and road:** speed, slope and air drag give the battery power needed.
2. **Battery pack:** 14S16P, 224 cells, about 3.98 kWh. Power gives current, voltage and charge.
3. **Cell heat:** heat made minus heat lost gives temperature and its rate of rise (dT/dt).

The CSVs show 4 of the 224 cells, to match the 4S1P bench pack. `current_A` is for one cell and `cell_temperature_C` is the hottest cell.

## Limits

- Mass, drag, efficiency, cell resistance and cooling are estimates. They are marked "assumed" in `scooter_params.m`.
- The internal short is an assumed heat ramp, so warning times are simulated and not measured.
- The model does not cover what happens inside a cell during a fire.
