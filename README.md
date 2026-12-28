# Ethiopia Air Quality Monitor — Flutter Web Dashboard

Flutter web frontend for the integrated air-quality monitoring project. It talks to the
Cloudflare Worker + D1 API in [`../backend`](../backend), which must be running (or
deployed) for live data. A self-contained mock mode is included for UI work without a
backend.

## Features

- **Overview** — live station cards (polled every 30 s, paused while the tab is hidden):
  temperature, humidity, MQ135 gas and DSM501A dust readings with status pills, 24 h
  sparklines, plus a quick inline AI comparison report.
- **Compare** — compare up to 4 stations over 24 h / 7 d / 30 d with real-time-axis line
  charts for each metric, an average-by-hour-of-day profile (for multi-day ranges),
  summary statistics table and CSV export.
- **History** — per-station history charts (gas, dust, temperature, humidity) and a
  paginated reading table with CSV export. 24 h / 7 d ranges are resampled server-side into
  15 min / 2 h buckets so the charts cover the full period.
- **Alerts** — threshold alarms, recoveries and sensor faults per station with counts and
  timestamps in local time (UTC+3).
- **Locations** — OpenStreetMap map with markers coloured by Good/Moderate/Poor status,
  station popups showing latest temperature/humidity/gas/dust, a toggleable client-side IDW
  dust surface (needs 3+ online stations) with legend, and a wind badge/arrow from
  Open-Meteo. Also includes place search through the backend geocode proxy, add-location
  dialog (with honeypot), and admin-only actions: edit details, link/unlink a sensor device,
  delete a location, and manage devices (register, copy one-time key, delete).
- **Analysis** — AI comparison report for 1–4 stations over 24 h / 7 d / 30 d, with
  overview, per-metric comparison, possible explanations, limitations, conclusion, data
  used, copy-to-clipboard and text download.
- **About & methodology** — architecture, sensors, thresholds, alert rules and disclaimers.
- Light / dark theme (persisted), responsive navigation rail (wide) / drawer (narrow),
  deep-linkable URLs with query parameters.

## Getting started

```bash
flutter pub get
flutter run -d chrome
```

By default the app calls `http://localhost:8787`, so start the backend first:

```bash
cd ../backend
npm install && npm run db:local && npm run db:seed
cp .dev.vars.example .dev.vars   # set ADMIN_KEY / AI_KEY / IP_SALT
npm run dev
```

### Build-time configuration (`--dart-define`)

| Flag | Default | Description |
| --- | --- | --- |
| `API_BASE_URL` | `http://localhost:8787` | Backend Worker base URL |
| `USE_MOCK` | `false` | `true` uses in-browser demo data (five stations, readings, weather, alerts, compare, analysis, geocode) with no backend; added locations are stored in `SharedPreferences` |

Examples:

```bash
# Work on the UI without a backend
flutter run -d chrome --dart-define=USE_MOCK=true

# Against a deployed Worker
flutter run -d chrome --dart-define=API_BASE_URL=https://air-quality-api.example.workers.dev
```

### Admin access

Open **Locations → Admin login** and enter the backend's `ADMIN_KEY` (verified against
`GET /api/devices`). The key is kept in memory only and cleared on reload. While admin is
active you can edit/link/delete locations and open **Devices** to register nodes. After
registering a device, copy its key immediately — it is generated and shown only once.

## Architecture

MVVM, feature-first, with Riverpod (`StateNotifier`) view models and a repository layer:

```
lib/
  main.dart                     entry point (path URL strategy)
  app/
    app.dart                    MaterialApp.router + themes
    router.dart                 go_router routes + AppScaffold (rail/drawer, theme toggle, mock banner)
    theme.dart                  light/dark themes, AppColors
  core/
    api_client.dart             Dio wrapper with error-detail extraction
    constants.dart              app name, default API URL, OSM tile constants
    idw.dart                    pure inverse-distance-weighting grid for the dust surface
    providers.dart              env flags, repository, theme mode, admin key
    csv_downloader*.dart        conditional web/stub CSV + report download
    page_visibility*.dart       conditional Page Visibility API helper
    widgets/
      charts.dart               TimeSeriesChart, SparklineChart, HourlyProfileChart
      ui.dart                   StatusPill, EmptyState, ErrorBanner, SectionHeader, InfoStatCard
  models/
    air_quality_models.dart     models, AirQualityThresholds, parseApiDateTime, formatters
  repositories/
    air_quality_repository.dart AirQualityRepository, ApiAirQualityRepository,
                                LocalStorageLocationRepository (mock + user locations),
                                MockAirQualityRepository
  features/
    overview/    presentation/{views,viewmodels}
    compare/     ...
    history/     ...
    alerts/      ...
    locations/   ...
    analysis/    ...
    about/       ...
```

- **`ApiAirQualityRepository`** maps every Worker endpoint (`/api/locations`, `/api/readings`,
  `/api/readings/latest`, `/api/weather`, `/api/alerts`, `/api/compare`, `/api/analysis`,
  `/api/geocode`, `/api/devices`) and sends `X-Admin-Key` for admin mutations.
- **Thresholds** are defined once in `AirQualityThresholds` and mirror `THRESHOLDS` in
  `backend/src/index.js` (gas moderate/poor 1500/2500 ADC; dust 300/1000 pcs).
- **Time handling:** the API returns epochs/ISO UTC strings; `parseApiDateTime` accepts ISO
  strings, numeric epoch seconds and milliseconds, and `formatAddisAbabaTime` renders
  Africa/Addis_Ababa (UTC+3) consistently.
- **Notifications:** views read immutable state; view models own loading/error/data state.
  API error details (`{detail: ...}`) are surfaced in user-facing error banners.

### Routes and query parameters

| Route | Query parameters | Notes |
| --- | --- | --- |
| `/` | — | Overview |
| `/compare` | — | Compare |
| `/history` | `location_id` | Preselects a station |
| `/alerts` | `location_id` | Preselects a station |
| `/analysis` | `location_ids` (comma-separated, up to 4) | Preselects stations |
| `/locations`, `/about` | — | |

Example deep link: `/analysis?location_ids=merkato,aastu`.

## Testing & analysis

```bash
flutter analyze
flutter test
```

- `test/models_test.dart` — thresholds, timestamp parsing, model JSON contracts (including
  `WeatherModel`).
- `test/idw_test.dart` — pure IDW grid interpolation rules.
- `test/repository_test.dart` — mock repository behaviour and local-storage admin rules
  (five seeded stations, mock weather).
- `test/api_repository_test.dart` — API repository request/response contract using a fake
  Dio adapter (no network).
- `test/overview_widget_test.dart` — overview rendering (five stations, metric tiles) in
  light and dark themes.
- `test/widget_test.dart` — full app smoke tests: navigation, mock banner, query-param
  preselection, analysis generation and compare screen.

## Deployment

```bash
flutter build web --release --dart-define=API_BASE_URL=https://<worker-url>
```

Upload `build/web` to Cloudflare Pages (or any static host). `web/_redirects` already
contains the SPA fallback (`/* /index.html 200`) required for path-based URLs.

## Limitations

Gas and dust values are uncalibrated relative readings, not certified measurements. AI
reports interpret measured statistics plus stored site notes; their explanations are
possibilities, not confirmed causes. See the in-app **About** page and the root
[`README.md`](../README.md) for the API reference and full project documentation.
