# SuvaMove

**Offline-first guided mobility, pain check-ins, and break reminders for desk workers, students, and drivers.**

[![CI](https://github.com/sasmitharavihara21-bot/SuvaMove/actions/workflows/ci.yml/badge.svg)](https://github.com/sasmitharavihara21-bot/SuvaMove/actions/workflows/ci.yml)

Prolonged sitting and screen work often cause neck, back, wrist, and shoulder stiffness, yet many people forget to move or struggle to track discomfort patterns. SuvaMove provides quick, guided mobility routines, local-first pain logging on an interactive body map, gentle break alerts, and recovery trends—all working without a network connection and syncing later via Firebase.

---

## Screenshots

Place screenshots under `docs/screenshots/` using these exact filenames:

| Screen | Expected File | Description |
| :--- | :--- | :--- |
| Body Map | `docs/screenshots/01_body_map.png` | Interactive front/back map, Today card, and suggested routine |
| Log Pain Sheet | `docs/screenshots/02_log_pain_sheet.png` | Pain slider, type chips, and trigger tags |
| Routine Library | `docs/screenshots/03_routine_library.png` | Quick time chips, For you, Recently used, and filters |
| Routine Detail | `docs/screenshots/04_routine_detail.png` | Best-for tags, pace toggle, and exercise preview |
| Guided Session | `docs/screenshots/05_guided_session.png` | Dark-navy timer player with side badge and skip option |
| Break Planner | `docs/screenshots/06_break_planner.png` | Next break card with Skip today and schedule list |
| Insights | `docs/screenshots/07_insights.png` | 7/30-day trend, SuvaPainCalendar, and weekly recap |
| Profile | `docs/screenshots/08_profile.png` | Work profile, voice/haptics, daily check-in, and sync |

---

## Features

All core flows operate **offline-first**: reads and writes hit the local SQLite (Drift) database immediately and queue changes for background sync when connectivity returns.

- **Body Map & Pain Logging**: Interactive front/back body map with pinch-to-zoom (`1x–2.5x`), zone labels toggle, "Nothing hurts today" level-0 check-in, 1-tap long-press quick log with Undo, trigger tags (max 3), and Pain History with search/tag/area filters and swipe-to-delete + Undo.
- **Routines & Builder**: 8 seeded preset routines (28 exercises), debounced search, area and quick-time chips (`3 min`, `5 min`, `10 min`), personalized "For you" row, "Recently used" row, "Done today" badges, sorting, favourites, and a custom routine builder with drag/arrow reorder and duration steppers.
- **Guided Session**: Dark-navy player with pre/post pain check, wake lock, haptics, optional `flutter_tts` voice cues (step start, `"Switch sides"`, rest, 3-2-1 countdown, completion), one-sided `Left side`/`Right side` splitting, `"Too painful? Skip"` logging, and `"Add 1 minute"` extension.
- **Break Planner & Reminders**: Recurring workday/study/driving break schedules capped at 60 local alarms (48 h window), `"Start now"` and `"Snooze 10 min"` notification actions, `"Skip today"` on the Next break card, and a device-local `"Daily check-in"` reminder with custom time picker.
- **Insights**: 7/30-day pain trend line chart with `"View as table"` accessibility toggle, `SuvaPainCalendar` month grid with day-detail bottom sheet, `"This week"` recap, `"Common triggers"` correlations (`>= 5` entries, `>= 1.5` difference), session stats, and non-medical highlights.
- **Profile & Account**: Profile editing, Light/Dark/System theme, Haptics & Voice switches, manual `"Sync now"` with status chip, password reset, and permanent account + cloud data deletion.

---

## Tech Stack

| Library | Purpose |
| :--- | :--- |
| `flutter_riverpod` | Reactive MVVM state management and dependency injection |
| `go_router` | Declarative navigation, auth guards, and `HomeShell` tabs |
| `drift` & `sqlite3_flutter_libs` | Type-safe local SQLite persistence (offline source of truth) |
| `firebase_core` & `firebase_auth` | User authentication and ID token retrieval |
| `dio` | HTTP client with auth-refresh interceptor for Firestore REST |
| `connectivity_plus` | Network-status detection to trigger background sync |
| `fl_chart` | 7/30-day pain trend visualization in Insights |
| `flutter_local_notifications`, `timezone`, `flutter_timezone` | Local scheduled break and daily check-in alerts |
| `flutter_tts` | Optional hands-free spoken guidance during sessions |
| `wakelock_plus` | Keeps the screen awake during active guided sessions |
| `shared_preferences` | Device-local preferences (theme, haptics, voice, daily check-in) |
| `google_fonts`, `flutter_svg`, `path_drawing` | Nunito typography and vector body-map / exercise illustrations |

---

## Architecture

```mermaid
flowchart TD
  UI["Presentation (Screens & Widgets)"] --> VM["Riverpod Providers & Notifiers"]
  VM --> Domain["Domain Services (Pure Dart)"]
  VM --> Repo["Repositories (Offline-First)"]
  Repo --> Drift["Drift / SQLite (Local Source of Truth)"]
  Repo --> Sync["SyncService"]
  Sync --> Rest["Firestore REST Client (Dio + Auth)"]
```

- `lib/app/`: App root (`SuvaMoveApp`), lifecycle listeners, and `go_router` configuration.
- `lib/core/`: Theme/tokens (`SuvaTheme`, `SuvaTokens`), `Result<T>`/`AppFailure`, validators, `HapticsService`, `TtsService`, `NotificationGateway`/`NotificationService`, and reusable widgets (`SuvaPainCalendar`, `SuvaBodyMap`, `SuvaStepCard`, state widgets).
- `lib/data/`: Drift database/tables/DAOs, `SeedService`, `AuthDataSource`, `FirestoreRestClient`/`RemoteCollection`, repositories, and `SyncService`.
- `lib/domain/`: Pure-Dart models and deterministic business services (`RecommendationService`, `SessionMachine`, `BreakScheduler`, `BreakNotificationPlanner`, `InsightsSummaryService`, `InsightsE7Service`, `RoutineDiscoveryService`, `SafetyService`).
- `lib/presentation/`: Feature screens and sheets (`auth`, `onboarding`, `home_shell`, `body_map`, `routines`, `session`, `breaks`, `insights`, `profile`).
- `lib/providers/`: Riverpod providers wiring repositories, domain services, and command notifiers.

---

## Offline/Online Sync

Every user-owned table carries 8 sync columns: `id`, `userId`, `createdAt`, `updatedAt`, `isDeleted`, `syncStatus` (`pending`/`synced`/`failed`), `syncAttempts`, and `lastError`.

```mermaid
sequenceDiagram
  participant UI as Screen
  participant Repo as Repository
  participant DB as Drift (SQLite)
  participant Sync as SyncService
  participant FS as Firestore REST

  UI->>Repo: Create / Update / Soft-Delete
  Repo->>DB: Write row (syncStatus = pending)
  Repo-->>UI: Immediate Result<T>
  Repo->>Sync: requestSync() (debounced)
  Sync->>DB: Query pending rows
  Sync->>FS: PATCH document (Bearer ID token)
  FS-->>Sync: 200 OK
  Sync->>DB: Mark syncStatus = synced
  Sync->>FS: POST :runQuery (updatedAt > lastSyncedAt)
  FS-->>Sync: Remote changes
  Sync->>DB: Upsert newer rows (last-write-wins)
```

---

## Firestore REST Endpoints

Base URL: `https://firestore.googleapis.com/v1/projects/{projectId}/databases/(default)/documents`

| Verb | URL Pattern | Purpose |
| :--- | :--- | :--- |
| `GET` | `/users/{uid}/{collection}/{docId}` | Fetch a single document |
| `PATCH` | `/users/{uid}/{collection}/{docId}?updateMask.fieldPaths=...` | Upsert (create or update) a document |
| `POST` | `/users/{uid}:runQuery` | Query documents where `updatedAt > since` |
| `DELETE` | `/users/{uid}/{collection}/{docId}` | Delete a document (account wipe) |

---

## Data Model & Migrations

Drift tables (`AppDatabase`, `schemaVersion = 3`):
- `ExercisesTable` (local seeded library, not synced), `PainEntries`, `Routines`, `RoutineItems`, `BreakSchedules`, `SessionLogs`, `Favourites`, `UserProfiles`, `SyncMeta`.

Migration history:
- **v1 -> v2**: Added nullable `pain_entries.triggers_json`.
- **v2 -> v3**: Added `exercises_table.sides_mode` (default `'both'`) and nullable `session_logs.skipped_json`; bumped seed `currentContentVersion` to `2` to update one-sided exercises without duplicating rows.

---

## Getting Started

1. **Prerequisites**: Flutter SDK (`3.47.0` / Dart `^3.13.0`), Android Studio / Android SDK, and **Developer Mode** enabled on Windows (`start ms-settings:developers`) for plugin symlinks.
2. **Firebase config**: Run `flutterfire configure` (if setting up your own Firebase project) so `lib/firebase_options.dart` and `android/app/google-services.json` match your project.
3. **Install & generate code**:
   ```powershell
   flutter pub get
   dart run build_runner build --delete-conflicting-outputs
   ```
4. **Run on Android emulator/device**:
   ```powershell
   flutter run -d emulator-5554
   ```
5. **Run tests & coverage**:
   ```powershell
   flutter analyze
   flutter test
   flutter test --coverage
   flutter test integration_test
   ```
6. **Build release APK**: Configure `android/key.properties` locally (git-ignored, never committed) and run:
   ```powershell
   flutter build apk --release
   ```

---

## Project Structure

```text
SuvaMove/
├── .github/workflows/       # ci.yml and build-apk.yml
├── android/                 # Android manifest, Gradle config, signing setup
├── assets/
│   ├── body/                # Body map SVG assets
│   ├── data/                # exercises.json (28), routines.json (8 presets)
│   └── exercises/           # Exercise illustration assets
├── integration_test/        # End-to-end integration tests
├── lib/
│   ├── app/
│   ├── core/
│   ├── data/
│   ├── domain/
│   ├── presentation/
│   └── providers/
└── test/                    # Unit, provider, and widget tests
```

---

## Testing Summary

Run `flutter test --coverage` locally or check the [CI workflow](https://github.com/sasmitharavihara21-bot/SuvaMove/actions/workflows/ci.yml) artifact `coverage-lcov` for current metrics:

| Area | Tests | Line Coverage |
| :--- | :---: | :---: |
| Total Suite (`flutter test`) | `[TBD — run flutter test]` | `[TBD — from coverage/lcov.info]` |
| `lib/core/` | `[TBD]` | `[TBD]` |
| `lib/data/` | `[TBD]` | `[TBD]` |
| `lib/domain/` | `[TBD]` | `[TBD]` |
| `lib/presentation/` | `[TBD]` | `[TBD]` |
| `lib/providers/` | `[TBD]` | `[TBD]` |

---

## Known Limitations

- **Android-first**: Notification channels/actions, Gradle signing, and testing target Android; iOS targets are not configured or tested.
- **Emulator TTS availability**: Some Android emulators lack an active TTS speech engine; SuvaMove catches this silently and shows a subtle hint in the session player.
- **Notification snooze in background**: `"Snooze 10 min"` relies on Android background isolate execution (`@pragma('vm:entry-point')`) and OEM battery optimization policies.

---

## Credits & Licences

- **Typography**: `Nunito` via `google_fonts` (SIL Open Font License 1.1).
- **Exercise Illustrations**: `[TBD — list illustration asset source / licence here]`.
- **Packages**: Open-source Flutter/Dart packages listed in `pubspec.yaml` (MIT / BSD-3-Clause / Apache-2.0).
- **Disclaimer**: Exercises, routines, and insights are general mobility content for everyday comfort and **not medical advice**. Stop if anything feels sharp and consult a healthcare professional for persistent or worsening pain.

---

Built by Anushad Kaveera for Kingston University CI6330 Coursework 2
