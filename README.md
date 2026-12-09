# EV scooter battery simulation

MATLAB and Simulink model of an electric scooter's battery, for the AI-Based EV Safety & Range Intelligence project. It makes the training data for the AI model and streams rides to the app backend.

Needs MATLAB R2026b and Simulink. No extra toolboxes.

## Run it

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
