# VOLTRA — EV Battery Safety & Range Intelligence (Flutter)

Android-first. Provider · Clean Architecture · go_router · responsive · dark theme default.

## Run

```bash
flutter create . --platforms=android      # once, generates android/ (keeps lib/ and pubspec.yaml)
flutter pub get
flutter run
```

Put these in `assets/images/` (already declared in pubspec):

| file | notes |
|------|-------|
| `logo.png` | the VOLTRA logo (splash + header; falls back to a bolt icon) |
| `car.png`  | transparent 3D car PNG, as in your reference (mirrored + cropped in code so the rear half leaves the left edge; falls back to a vector silhouette) |

## Structure

```
lib/
  main.dart, app.dart, injection.dart        composition root
  core/        constants (thresholds), theme, router, responsive utils
  shared/      reusable widgets (chart, bars, cards, shell, status UI)
  features/
    telemetry/ domain (entity, repo, use cases) · data (simulated + HTTP sources) · presentation (provider, Splash/Home/Details)
    history/   charging sessions + session detail
    settings/  persisted settings (shared_preferences)
    trip/      Phase 2 planner + result (mock data source)
    alerts/    warning banner, connection lost, recovered, full-screen critical overlay
```

Dependency rule: `presentation → domain ← data`. Domain has no Flutter imports.

## Responsive behaviour

| Width | Navigation | Home | Other pages |
|-------|-----------|------|-------------|
| < 600 (phones) | bottom bar | 1 column; metric cards wrap 3 → 2+1 on very narrow screens | full width |
| 600–759 (small tablets) | bottom bar (rail from 720) | 1 column, centred (max 640) | centred, max 900 |
| ≥ 760 (tablets, landscape, desktop) | side rail | 2 columns: status + car + gauge │ metrics + data strip | History becomes a 2–3 column grid, Details puts chart and tiles side by side |

Building blocks (in `lib/shared/widgets/` and `lib/core/utils/responsive.dart`):
`PageBody` (centre + max width), `AdaptiveGrid` (as many equal-height columns as fit, no fixed aspect ratio so nothing overflows),
`AdaptiveRow` (side by side or stacked), and size-from-width widgets (`VehicleHero`, `RiskGauge`).
System text size is honoured up to 1.35×.

Rule when adding widgets: do **not** put a `LayoutBuilder` inside an `AdaptiveGrid` tile (its rows use `IntrinsicHeight`).

## Dynamic behaviour

- **Settings → "Use simulated data"** switches between the built-in demo feed and the FastAPI server, live, without restart.
- **Server address** is editable; **Test connection** pings it.
- Home → **Run live safety demo** plays Normal → Warning (banner) → Critical (overlay) → Back to normal.
- Temperature unit (°C/°F) and theme (dark/light/system) apply everywhere instantly.
- Status colors, thresholds and alert cooldown all live in `core/constants/thresholds.dart`.

## Connecting the real backend

`ApiConfig.livePath` (`/live`) and the JSON keys in `Telemetry.fromJson` are the only things to align with `main.py`.
Accepted keys: `soc`, `voltage`, `current`, `temperature` (or `cell_temperature`), `risk` (0–1 or 0–100),
`time_to_critical` (null = no danger, 0 = critical now), `status`, `charging`, `ambient_temp`, `power`,
`gradient`, `heat_generation`. If your server pushes over WebSocket instead of polling, add a new
`TelemetrySource` implementation; nothing else changes.

## Android notes

Vibration/sound use built-in `HapticFeedback` / `SystemSound`. For HTTP (non-HTTPS) to a LAN server add to
`android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<application android:usesCleartextTraffic="true" ...>
```

Background phone notification (app closed) is not included yet; add `flutter_local_notifications` and a foreground service when you wire the real server.
