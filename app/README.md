# VOLTRA app (Flutter)

The same app as the website in `web/`, rebuilt in Flutter so it runs as an Android and iPhone app **and** as a website. Same screens, same colours, same alerts, same server.

| Screen | What it does |
|---|---|
| Home | Battery charge, the scooter, fire-risk gauge, temperature, rate of rise, time to 60 °C, live charts, the battery check-up, and "Simulate a problem" |
| Trip | Pick From and To (OpenStreetMap), check the road, hills and charge, then ride it on the map with MATLAB or a saved ride. The GRU path tracker runs on the device |
| History | Alerts since the app opened, and the 11 saved rides |
| Settings | Server address, sound, vibration, °C or °F |

The switch at the top picks the battery source, as on the website: **4S pack** (ESP32), **Ola S1 Pro** (MATLAB Simulink), or **Saved rides** (built in, needs no server).

## Run it

Install Flutter (3.50 or newer), then from this folder:

    flutter pub get
    flutter run -d chrome                     # website
    flutter run                               # phone or emulator

Connect it to the Render server by building with its address, or type it in Settings:

    flutter run -d chrome --dart-define=SERVER_URL=https://voltra-server.onrender.com
    flutter build web --release --dart-define=SERVER_URL=https://voltra-server.onrender.com
    flutter build apk --release --dart-define=SERVER_URL=https://voltra-server.onrender.com

On the website, `?server=https://...` and `?source=sim|live|matlab` at the end of the link work too.
GitHub Pages builds and publishes it whenever `app/` changes (`.github/workflows/website.yml`, repository variable `SERVER_URL`).

## Where things are

    lib/
      main.dart            the shell: navigation, source switch, warning banner, full-screen critical alert
      telemetry.dart       readings from the server (/api/latest, /api/sources) or a saved ride, alert levels
      settings.dart        saved settings, server address
      range.dart           range and charge estimate (same constants as matlab/scooter_params.m)
      places.dart          place search, road route and hills (Nominatim, Photon, Open-Meteo, OSRM)
      path_tracker.dart    the GRU path tracker, reading assets/path_tracker.bin
      route_sim.dart       simulated GPS along the road, fed to the path tracker
      screens/             home, trip, history, settings
      widgets/             chart, scooter, gauges, map, ride story, buttons
    assets/
      rides/*.json         the saved rides (copied from web/public/rides)
      rides_index.json     their names (copied from web/src/rides.json)
      path_tracker.bin     the path tracker weights (copied from web/public)

After `npm run rides` or `python model/score_rides.py` changes the website's rides, copy them here too:

    cp ../web/public/rides/*.json assets/rides/ && cp ../web/src/rides.json assets/rides_index.json

## Tests

    flutter test

They check the alert levels, the server reply parsing, every saved ride, the range estimate, and that the path tracker gives the same answer as the website's.
