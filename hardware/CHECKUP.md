# Building the battery check-up

The plan for adding the check-up to our ESP32 and testing it on the bench, **with no battery involved**.

## What we are building

Most battery alarms only watch. Ours runs a test to find out *why* the battery is hot.

| Step | ESP32 does this | If the battery is healthy | If it is not |
|---|---|---|---|
| 1. Load off, 60 s | Opens a relay | It stops heating | **Still heating: cell fault** |
| 2. Fan on, 60 s | Closes a second relay | It cools down | **Not cooling: cooling blocked** |

Why step 1 works: riding makes heat only while current flows. A damaged cell makes heat by itself, so switching the load off does not stop it.

> **Safety**
> - Build and test everything on the metal rod below. **Keep the battery disconnected** until sir has checked the BMS wiring.
> - Heaters get hot. Keep the rig off paper and cloth, and never leave it running alone.
> - On a real scooter, the load may only be switched off when the scooter has stopped.

## Parts

| Part | How many | If the lab doesn't have it |
|---|---|---|
| ESP32 and our 4 temperature sensors | Already built | |
| 2-channel relay module, 5 V | 1 | Two single relays. Or no relay: unplug by hand when the ESP32 says "Load OFF". |
| DC fan, 12 V or 5 V | 1 | Wave a notebook |
| 1 kΩ resistors, ¼ W | 30 | 150 Ω ones with a 5 V supply |
| 12 V adapter, 1 A or more | 1 | Lab bench supply set to 12 V |
| Steel bolt or rod, about the size of a cell | 1 | Any solid metal piece, 60–120 g |
| Push button | 1 | Type `c` in the Serial Monitor |
| Active buzzer, 3.3–5 V | 1 | Leave it out. The LED still blinks. |
| Foam or thermocol cup | 1 | Thick cloth |
| Tape, wires | | |

Don't use a real cell as the metal piece, not even a dead one.

## Make the fake battery

The metal rod plays the battery. Two heaters play the two kinds of heat.

1. Join 15 of the 1 kΩ resistors **in parallel** (all left legs together, all right legs together). This is **heater A, "riding"**. On 12 V it makes about 2 W.
2. Make a second one the same way. This is **heater B, "hidden fault"**.
3. Tape both flat against the rod. Use many small resistors as listed, not one big one: a big resistor stays hot after it is switched off, and the test would call that a fault.
4. Tape the three pack sensors to the rod, away from the resistors. Leave the fourth in open air, away from the fan.

## Wiring

Our first circuit stays exactly as it is. Add:

| From | To |
|---|---|
| Relay VCC | ESP32 5V (VIN) |
| Relay GND | ESP32 GND |
| Relay IN1 (load) | ESP32 GPIO26 |
| Relay IN2 (fan) | ESP32 GPIO27 |
| Button | Between GPIO32 and GND |
| Buzzer + / − | GPIO33 / GND |

The heater side runs from the 12 V adapter, separate from the ESP32:

```
12 V +  -->  ACS712 IP+   ACS712 IP-  -->  relay 1 COM   relay 1 NO  -->  heater A  -->  12 V -
12 V +  -->  relay 2 COM  relay 2 NO  -->  fan (12 V)  -->  12 V -
12 V +  -->  hand switch  -->  heater B  -->  12 V -
```

- Use the relay's **NO** terminal. If the ESP32 loses power, the load switches off by itself.
- With a 5 V fan, give it its own 5 V supply. Don't power the fan or heaters from the ESP32 or the laptop's USB.
- Take the battery wires off the ACS712 first. The battery and the adapter must never be connected together.

## Load the code

1. Open `hardware/ev_monitor/ev_monitor.ino` in the Arduino IDE. `checkup.h` must be in the same folder.
2. Board: **ESP32 Dev Module**. Libraries: **OneWire** and **DallasTemperature**.
3. Upload, then open the Serial Monitor at 115200 baud, line ending **Newline**.

**Check the relays:** relay 1 (load) should be on at first. Type `c`: it switches off at once, and relay 2 (fan) switches on 60 seconds later. If they work backwards, change `RELAY_ON LOW` to `RELAY_ON HIGH` near the top.

| Command | What it does |
|---|---|
| `c` or the button | Start a check-up |
| `r` | End it and switch the load back on |
| `a` | Automatic check-ups on or off |
| `m` | CSV mode, for the website |

**Set up the sensors once, in this order.** The settings from the old sketch don't carry over.

| Command | What it does |
|---|---|
| `reset` | Forget all settings. (`r` alone means something else here: load back on.) |
| `ref3.28` | The voltage you measure on the 3V3 pin |
| `acs20` | The number on the current sensor chip: `acs5`, `acs20` or `acs30` |
| `z` | Set current to zero. Nothing connected to the sensor. |
| `v15.51` | The battery voltage you measure |

Type `a` first while testing, so it doesn't start by itself.

This code has been tested on a computer but **not yet on a real ESP32**.

## First test: no parts needed

This works with just the ESP32 and sensors.

1. Type `c`. The `#check` lines count down from 60. At **35**, pinch a pack sensor between your fingers, and hold until it gives an answer.
2. It should say `cell_fault`, because the sensor kept heating with the load off.
3. Type `r`, let the sensor cool, and type `c` again without touching it. It should say `hard_use`.

If both work, the idea works on our hardware. Film this.

## The real experiment

| Test | Heater A | Heater B | Rod | Right answer |
|---|---|---|---|---|
| Hard riding | On | Off | Open air | `hard_use` |
| Hidden fault | On | **On** | Open air | `cell_fault` |
| Blocked cooling | On | Off | Inside the foam cup | `blocked` |

For each run:

1. Start with the rod at room temperature.
2. Switch on and heat for about 4 minutes, until it is 8–10 °C above the air.
3. Press the button. Don't touch anything for 2 minutes.
4. Write down the answer and both numbers from the last `#check` line.
5. Type `r`, switch the heaters off, and cool the rod with the fan.

In the blocked test, heater A goes off with the load, like the other tests. The foam is what stops the cooling.

**Do each test 5 times, 15 runs in all, about 3 hours.** Let one person run heater B secretly, so whoever reads the screen doesn't know the right answer.

| Run | Test | Temperature at start | Heating (°C/s) | Cooling | Answer | Right? |
|---|---|---|---|---|---|---|
| 1 | | | | | | |
| 2 | | | | | | |
| 3 | | | | | | |

This table is worth more to sir than any simulated number, because it is measured.

## If the answers are wrong

| Problem | Likely reason | Fix |
|---|---|---|
| Hard riding says `cell_fault` | Heat stored in the heater is still reaching the sensor | In `checkup.h`, raise `SETTLE` from 30 to 60 |
| Hidden fault says `hard_use` | Heater B is too weak | Add more resistors, or check its wiring |
| Blocked says `hard_use` | The rod was not hot enough | Heat it to at least 8 °C above the air |
| Hard riding says `blocked` | The fan is weak or pointing away | Point the fan at the rod |
| Always `unsure` | A sensor is loose, or the load didn't switch off | Check the sensor wires, then relay 1 |

If you change a number in `checkup.h`, change it once and redo all 15 runs. Tuning it run by run until it looks right would make the result meaningless.

## Show it on the website

Start the bridge as usual. The check-up appears on the Home page by itself:

    python hardware/esp32_bridge.py --online
