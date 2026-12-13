# MapNote v1.0.8 — Architecture Diagram

Generated: `2026-12-14`

This document describes the **current** architecture after the single-edition unification
(`automotion` default, no `work`/`automotion` flavours). All layers are in `lib/`
under `src/`.

---

## 1. High-Level Data Flow

```mermaid
flowchart TD
    %% UI Layers
    subgraph UI ["UI Layer"]
        direction TB
        A[Place Screens]:::ui
        B[AutoMotion Dashboard]:::ui
        C[Smart Insights]:::ui
    end

    %% Parsing & Input
    subgraph Input ["Location & Parsing"]:::input
        direction TB
        D[Location Parsing]:::input
        E[Location Hub]:::input
    end

    %% Core Logic
    subgraph Core ["Core Logic"]:::core
        direction TB
        F[Riverpod Providers]:::core
        G[AutoMotionService]:::core
        H[DailyTrackEngine]:::core
        I[Motion Gate / FSM]:::core
    end

    %% Storage
    subgraph Storage ["Local Storage"]:::storage
        direction TB
        H1[Hive Box: places]:::storage
        H2[Hive Box: settings]:::storage
        H3[Hive Box: daily_gps_summary]:::storage
        H4[Encrypted Vault]:::storage
        H5[Google Drive Backup]:::storage
    end

    %% Services
    subgraph Services ["Platform Services"]:::services
        direction TB
        I1[ForegroundTrackingService.kt]:::services
        I2[MotionSensorChannel.kt]:::services
        I3[FusedLocationService]:::services
    end

    %% Connections
    A --> D
    D --> E
    E --> F
    F --> G
    F --> H
    G --> I1
    G --> I2
    H --> H3
    H3 --> H4
    H3 --> H5
    G -->|step increments| H
    H -->|daily summary| H3
    C -->|reads local summary only| H3
    style ui fill:#E3F2FD,stroke:#1976D2,stroke-width:2px
    style core fill:#FFF3E0,stroke:#FB8C00,stroke-width:2px
    style input fill:#E8F5E9,stroke:#388E3C,stroke-width:2px
    style storage fill:#F1F8E9,stroke:#689F38,stroke-width:2px
    style services fill:#F3E5F5,reda::stroke:#AB47BC,stroke-width:2px
```

---

## 2. Component Details

### 2.1 `AutoMotionService` ↔ `DailyTrackEngine`

- **AutoMotionService** (`lib/src/services/auto_motion_service.dart`) owns the
  native `ForegroundTrackingService` (`ForegroundTrackingService.kt`) via
  `com.routenote.routenote/tracking` MethodChannel.
- **DailyTrackEngine** (`lib/src/services/daily_track_engine.dart`) is the
  GPS‑only daily tracker (distance + max speed while the app is open).
- Both share the **same** `ForegroundTrackingService` instance — when either is
  recording, the service stays alive; when both are idle, it stops.
- Data flows:
  - `AutoMotionService` → `ForegroundTrackingService` (native location + step counter)
  - `DailyTrackEngine` → same `ForegroundTrackingService` (GPS fixes only)
  - Step counter (`StepCounterService`) feeds **both** services via `increments` broadcast

### 2.2 Privacy Gateway: `DailyGpsSummary` ↔ `Smart Insights`

- **`DailyGpsSummary`** persists to Hive (`daily_gps_summary` box) with these
  fields:
  - `totalKm`, `maxSpeedKmh` ✅
  - `walkKm`, `runKm`, `vehicleKm` ✅
  - `stepCount` ✅
  - `lastLatitude`, `lastLongitude` ✅ (nullable, for trip resumption only)
  - `path`, `trackPoints` ✅ (geometry for map display, **not** sent to cloud)
- **Smart Insights** reads **only** the aggregated metrics (`totalKm`,
  `maxSpeedKmh`, `stepCount`, `walkKm`/`runKm`/ `vehicleKm`) from the local
  Hive box. It **never** accesses `lastLatitude`/`lastLongitude`/`path`/`trackPoints`.
- **No GPS coordinates, place names, or raw sensor data leaves the device.**
  Any future cloud sync (Gemini/Drive) operates on anonymised aggregates only.

### 2.3 `LocationHub` — Single OS Location Client

- `LocationHub` (`lib/src/services/location_hub.dart`) is the **one** OS location
  client for the entire app.
- All consumers (daily trackers, AutoMotion, Qibla compass) acquire through
  this hub; it reference‑counts and serves the strongest tier any consumer wants.
- Guarantees: **exactly one** platform subscription, never stacked; released
  (not merely cancelled) when the last consumer leaves.

### 2.4 Riverpod Providers (Canonical)

| Provider | Purpose |
|----------|---------|
| `hiveDatabaseProvider` | Hive CE instance (2.20.x) |
| `settingsRepositoryProvider` | `locale`, `theme_mode`, `last_synced`, `is_logged_in`, `auth_user`, `cloud_ai_enabled`, `dismissed_insights`, `healthLogKey='health_events'` |
| `placeRepositoryProvider` | `PlaceRepository` → `PlaceLocalDataSource` → Hive box |
| `autoMotionServiceProvider` | `AutoMotionService` (starts/stops foreground service) |
| `gpsTrackerProvider` | `GpsTrackerService` (daily GPS tracker) |
| `foregroundTrackingServiceProvider` | `ForegroundTrackingService` (shared) |
| `locationHubProvider` | `LocationHub` (single OS client) |
| `adaptiveEngineOrchestratorProvider` | FSM gate (activity state, speed, fix age) |
| `motionGateProvider` | Gate that forwards **zero** samples while state is not confirmed vehicle |
| `stepCounterServiceProvider` | `StepCounterService` (hardware pedometer) |

### 2.5 Encrypted Vault & Drive Backup

- **Encrypted Vault** (`lib/src/data/vault/`) — AES‑256 box with own key, separate
  from `places`/`settings`. Every failure degrades to default; tuning file never
  disables classification.
- **Google Drive Backup** (`lib/src/data/remote/`) — scope `drive.appdata`, opt‑in
  only when `cloud_ai_enabled` is true. Key travels in `x-goog-api-key` header, **never**
  in URL. Transport errors surface as opaque `AgentException` messages.

---

## 3. Key Privacy Guarantees

| Data Type | Stored | Sent to Cloud | UI Surface |
|-----------|--------|---------------|------------|
| Raw GPS fixes | Hive (`path`, `trackPoints`) ✅ | ❌ Never | Map view only |
| Last fix coords | Hive (`lastLatitude`/`lastLongitude`, nullable) ✅ | ❌ Never (trip resumption only) | None |
| Place names/notes | Hive (`places` box) ✅ | ❌ Never (opt‑in Drive backup only) | Place screens only |
| Step count | Hive (`stepCount`) ✅ | ❌ Never (local only, Smart Insights) | AutoMotion dashboard, Smart Insights summary |
| Distance/speed | Hive (`totalKm`, `maxSpeedKmh`, per‑mode) ✅ | ❌ Never (local summaries only) | Smart Insights, dashboard |
| Activity classification | Inferred locally ✅ | ❌ Never | Motion events, dashboard |

---

## 4. Channel Wiring

| Channel | Direction | Purpose |
|---------|-----------|---------|
| `com.routenote.routenote/tracking` | Dart ↔ Kotlin | `ForegroundTrackingService` start/stop + permissions |
| `com.routenote.routenote/motion` | Dart ↔ Kotlin | Accelerometer + gyroscope samples (see `MotionSensorChannel.kt`) |
| `x-goog-api-key` header | Dart → Gemini API | Gemini `generateContent` opt‑in, never in URL |

---

## 4. Prohibited Patterns (per `DESIGN.md` §7)

- ❌ Raw `Colors.white`/`Colors.black` in widget `Text`/`decoration`
- ❌ `EdgeInsets.only(left: …)` / `.only(right: …)` in `lib/`
- ❌ Hard‑coded `fontSize` / `fontWeight` outside `TextTheme`
- ❌ Concatenating translated strings (`$l10n.a + $l10n.b`)
- ❌ Skipping `AppRadii` for a custom radius

---

## 5. Quick Reference Cheat‑Sheet

| Token | Light | Dark |
|-------|-------|------|
| `primaryBlue` | `#145CFF` | `#00CFFF` (secondaryCyan) |
| `lightBackground` | `#FFFFFFFF` | `#FF000000` (darkBackground) |
| `lightSurface` | `#FFF9F9FB` | `#FF0A0A0A` (darkSurface) |
| `lightTextPrimary` | `#0A0A0A` | `#FFFFFFFF` (darkTextPrimary) |
| `lightTextMuted` | `#4A4A4A` | `#8E8E93` (darkTextMuted) |
| `lightBorder` | `primaryBlue @ 15%` | `secondaryCyan @ 20%` (darkBorder) |
| `lightBorderStrong` | `primaryBlue @ 25%` | `secondaryCyan @ 30%` (darkBorderStrong) |
| `motionDrive` | `#1E6BFF` | `#1E6BFF` (same) |
| `motionWalk` | `#128C46` | `#128C46` (same) |
| `motionRun` | `#8E24AA` | `#8E24AA` (same) |
| `motionStop` | `#B26A00` | `#B26A00` (same) |
| `card` | `20` | `20` |
| `sheet` | `28` | `28` |
| `input` | `16` | `16` |
| `row` | `14` | `14` |

---

*Last updated: 2026‑12‑14 (v1.0.8 release)*
