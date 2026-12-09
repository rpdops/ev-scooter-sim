# VOLTRA Design System & Mobile-to-4K Architecture

## Overview

VOLTRA uses a modern, minimalist **Hybrid Glassmorphism + Neumorphism** design system built to adapt seamlessly across every viewport size—from **mobile phones (`< 600px`)** up to **4K / ultra-wide displays (`≥ 1600px`, tested at `3840×2160`)**.

---

## 1. Visual Language: Glassmorphism + Neumorphism

### Design Tokens (`lib/core/theme/voltra_colors.dart`)

- **Neumorphic Matte Canvas**:
  - Light mode `bg`: `#D3DCE6` | `card`: `#DCE3EC` (soft muted slate to prevent eye strain)
  - Dark mode `bg`: `#131B26` | `card`: `#192331`
- **Neumorphic Shadows**:
  - `neuLight`: Top-left highlight (`#EFF4F9` light / `#263549` dark)
  - `neuDark`: Bottom-right depth shadow (`#A6B4C6` light / `#090E15` dark)
- **Glassmorphism Surfaces**:
  - `glassFill`: Translucent frosted surface (`#A8DEE5EE` light / `#991A2433` dark)
  - `glassBorder`: Specular edge highlight (`#99F1F5FA` light / `#26FFFFFF` dark)
- **Safety Status Colors (Constant across themes)**:
  - `accent`: `#3B82F6` (Electric Blue)
  - `normal`: `#2ECC71` (Safe)
  - `warning`: `#F5A623` (Caution)
  - `critical`: `#E5484D` (Danger)
  - `offline`: `#7A8794` (Disconnected)

### Core Surface Primitives (`lib/shared/widgets/v_card.dart`)

1. **`VCard` (Extruded Glass-Neumorphic Card)**
   - Combines prominent dual-directional neumorphic outer shadows (`-6,-6` highlight + `7,7` depth) with a `BackdropFilter` frosted glass interior and diagonal specular gradient.
2. **`NeuWell` (Recessed / Inset Surface)**
   - Soft sunken container used for `BatteryBar` tracks, `MetricCard` icon wells, `DataStrip` cells, `VehicleHero` SOC readout, and `SettingsPage` icon badges.
3. **`NeuPill` (Tactile Pill)**
   - Soft extruded pill used for `ConnectionIndicator`, `StatusBanner` icon orb, battery hotspot markers, and preview badges.

### Ambient Canvas (`lib/shared/widgets/glass_background.dart`)

- Responsive radial glow orbs scale proportionally with `min(width, height)` (`0.45x` to `2.2x` on 4K displays) so glass surfaces always have gentle depth behind them without clipping.

---

## 2. Mobile-to-4K Responsive System

### Breakpoints (`lib/core/utils/responsive.dart`)

| Tier (`ScreenSize`) | Width Range | Target Devices | Padding | Gap | Max Content Width | Scale Factor |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `compact` | `< 600px` | Mobile phones | `16–20px` | `14px` | `∞` | `0.88–1.15` |
| `medium` | `600–1023px` | Tablets, foldables | `24px` | `16px` | `920px` | `0.88–1.15` |
| `expanded` | `1024–1599px` | Laptops, desktops | `32px` | `20px` | `1320px` | `1.08` |
| `ultraWide` | `≥ 1600px` | 2K / 4K / Ultrawide | `44px` | `24px` | `1880px` | `1.18` |

### Adaptive Navigation (`lib/shared/widgets/main_shell.dart`)

- **Mobile (`< 720px`)**: Floating glass-neumorphic bottom pill dock (`66px` tall, `26px` radius) with an extruded neumorphic active tab capsule.
- **Tablet / Desktop (`720–1439px`)**: Frosted glass `NavigationRail` on the left.
- **Large Desktop / 4K (`≥ 1440px`)**: Extended glassmorphic sidebar (`215px` wide) with `VOLTRA` branding header and full labels.

### Page-by-Page Adaptations

- **`HomePage`** (`lib/features/telemetry/presentation/pages/home_page.dart`):
  - `< 760px`: Single-column layout.
  - `760–1499px`: 2-column bento grid (Status + Vehicle + Risk Gauge | Metrics + Data Strip).
  - `≥ 1500px` (4K): 3-column bento dashboard (Status + Vehicle | Risk Gauge + Demo | Metrics + Data Strip).
- **`DetailsPage`** (`lib/features/telemetry/presentation/pages/details_page.dart`):
  - Side-by-side chart + telemetry tiles on `≥ 900px`, with chart height expanding to `380px` on 4K.
- **`TripPlannerPage` & `TripResultPage`**:
  - 2-column split layout on `≥ 960px` desktops and 4K displays.
- **`HistoryPage`** (`lib/features/history/presentation/pages/history_page.dart`):
  - `AdaptiveGrid` scales from 1 column on mobile up to **4 columns** on 4K (`≥ 1600px`).
- **`SettingsPage`** (`lib/features/settings/presentation/pages/settings_page.dart`):
  - 2-column bento layout on `≥ 960px` desktops and 4K displays.

---

## 3. Modified & Added Files

- `lib/core/utils/responsive.dart` — 4-tier mobile-to-4K breakpoints, padding, radius, and scale helpers.
- `lib/core/theme/voltra_colors.dart` — Soft matte neumorphic canvas + shadow tokens + glassmorphic fills.
- `lib/core/theme/app_theme.dart` — Updated Material 3 theme, segmented buttons, inputs, and switches.
- `lib/shared/widgets/glass_background.dart` — Viewport-scaled ambient radial glow canvas.
- `lib/shared/widgets/v_card.dart` — Hybrid Glass + Neumorphic `VCard`, recessed `NeuWell`, and `NeuPill`.
- `lib/shared/widgets/battery_bar.dart` — `NeuWell` track with glowing gradient fill.
- `lib/shared/widgets/main_shell.dart` — Floating mobile pill dock, side rail, and 4K extended sidebar.
- `lib/shared/widgets/connection_indicator.dart` — `NeuPill` status indicator.
- `lib/features/telemetry/presentation/widgets/metric_card.dart` — Recessed `NeuWell` icon badge + extruded `VCard`.
- `lib/features/telemetry/presentation/widgets/status_banner.dart` — Extruded `NeuPill` icon orb + glassmorphic banner.
- `lib/features/telemetry/presentation/widgets/vehicle_hero.dart` — Recessed `NeuWell` SOC readout + glassmorphic hero frame.
- `lib/features/telemetry/presentation/widgets/risk_gauge.dart` — Glass-neumorphic card + recessed gauge track.
- `lib/features/telemetry/presentation/widgets/data_strip.dart` — 3-column recessed `NeuWell` readout cells.
- `lib/features/telemetry/presentation/pages/home_page.dart` — 1-col / 2-col / 3-col 4K bento dashboard.
- `lib/features/telemetry/presentation/pages/splash_page.dart` — Responsive glass-neumorphic splash screen.
- `lib/features/telemetry/presentation/pages/details_page.dart` — Wide split layout + 4K chart sizing.
- `lib/features/trip/presentation/pages/trip_planner_page.dart` — Wide 2-column layout + `NeuWell` battery card.
- `lib/features/trip/presentation/pages/trip_result_page.dart` — Wide 2-column layout + glass-neumorphic verdict.
- `lib/features/trip/presentation/widgets/route_map.dart` — Live OpenStreetMap (`flutter_map`) with GPS centering, auto-fit route bounds, and thermal-colored polylines inside `VCard`.
- `lib/features/trip/data/trip_repository_impl.dart` — Real GPS location (`geolocator`), Nominatim geocoding, and OSRM road routing.
- `lib/features/trip/domain/entities/trip.dart` — `RoutePoint` updated to `(lat, lng, temperature)`.
- `lib/features/history/presentation/pages/history_page.dart` — Up to 4 columns on 4K.
- `lib/features/settings/presentation/pages/settings_page.dart` — `NeuWell` icon badges + 2-column desktop/4K layout.
- `test/responsive_screens_test.dart` — Automated layout tests across `390×844`, `800×1024`, `1440×900`, and `3840×2160`.
