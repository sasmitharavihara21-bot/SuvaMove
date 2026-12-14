# SuvaMove — 10-Minute Presentation, Live Demo & Code Walkthrough Script

**Total Duration:** 10 minutes (`1.0 + 2.0 + 3.0 + 2.0 + 1.5 + 0.5 = 10.0 min`)

---

## Slide Deck Outline (with Timings)

### Slide 1 — Idea and Target Users (1.0 min)
- **Problem**: Desk workers, students, and drivers develop neck, back, wrist, and shoulder stiffness from prolonged sitting and screen use.
- **Target Users**: Everyday knowledge workers and drivers needing quick, low-friction 3–10 minute mobility resets—not athletic workout plans.
- **Differentiator**: Offline-first pain tracking on an interactive body map paired with cautious, non-medical trigger insights and scheduled break alerts.
- **Speaker Note**: *Generic fitness trackers focus on calories and workouts, whereas SuvaMove helps desk workers, students, and drivers notice discomfort patterns and take short, offline-ready mobility breaks.*

### Slide 2 — Main Functionalities (2.0 min)
- **Body Map & Pain History**: Interactive front/back silhouette (`1x–2.5x` zoom), Today card, 1-tap long-press quick log, max-3 trigger tags, and swipe-delete with Undo.
- **Routines & Guided Session**: 8 preset routines (28 exercises), quick-time/area filters, custom builder, dark-navy timer with `Left/Right side` split, optional `flutter_tts` voice cues, skip, and `+1 min`.
- **Breaks, Insights & Profile**: Recurring break alerts (`Start now` / `Snooze 10 min`), device-local daily check-in, 7/30-day trend + table toggle, `SuvaPainCalendar`, `"Common triggers"`, and account/sync controls.
- **Speaker Note**: *Every core feature—from pain check-ins and guided sessions to break reminders and recovery charts—works immediately offline via Drift and syncs automatically when connectivity returns.*

### Slide 3 — Architecture & Riverpod State Management (1.5 min, Part 1 of Implementation)
- **Layered MVVM**: `Presentation` screens watch `Riverpod` view models/notifiers, which coordinate pure-Dart `Domain` services and offline-first `Repositories`.
- **State Primitives**: `StreamProvider` for live Drift DAO streams, `Provider` for derived projections (`filteredRoutinesProvider`, `insightsSummaryProvider`), and `Notifier`/`AsyncNotifier` for commands.
- **Error Handling**: Every repository and network boundary returns `Result<T>` / typed `AppFailure` mapped through `ErrorMapper` with plain-language copy.
- **Speaker Note**: *Keeping business logic in pure-Dart domain services and wiring UI through Riverpod stream and notifier providers keeps screens thin and makes unit testing deterministic.*

### Slide 4 — Backend, Sync & Schema Migrations (1.5 min, Part 2 of Implementation)
- **Firestore REST & Libraries**: `dio` calls `/users/{uid}/{collection}/{docId}` (`GET`, `PATCH`, `DELETE`) and `:runQuery` (`POST`) with Firebase Auth Bearer refresh on `401`; paired with `drift`, `go_router`, `fl_chart`, `flutter_local_notifications`, and `flutter_tts`.
- **Offline/Online Sync**: Writes save to Drift with `syncStatus = pending`, trigger debounced `SyncService` push with `[2, 4, 8, 16, 32]s` backoff, and pull via `updatedAt > lastSyncedAt` using last-write-wins.
- **Schema Migrations**: Drift `AppDatabase` evolved cleanly from `v1 -> v2` (`pain_entries.triggers_json`) to `v3` (`exercises_table.sides_mode`, `session_logs.skipped_json` + seed `contentVersion = 2`).
- **Speaker Note**: *Using Cloud Firestore's REST API behind a Dio interceptor gives us explicit control over token refresh, retry backoff, and last-write-wins conflict resolution without locking into the Firestore SDK cache.*

### Slide 5 — Testing & Git History (0.5 min)
- **Automated Quality Gates**: GitHub Actions CI (`ci.yml`) runs `build_runner`, `flutter analyze`, and `flutter test --coverage` on `main` and `develop`.
- **Test Coverage**: Total suite `[FILL]` tests passing; line coverage `[FILL]%` (`lib/core` `[FILL]%`, `lib/data` `[FILL]%`, `lib/domain` `[FILL]%`, `lib/presentation` `[FILL]%`, `lib/providers` `[FILL]%`).
- **Git Workflow**: Feature branches (`feature/database`, `feature/sync-engine`, `feature/guide-session`, `feature/add`, etc.) merged into `main` with clear milestone commits.
- **Speaker Note**: *All features were developed on dedicated branches, verified with static analysis and unit/widget tests in CI, and merged cleanly into `main`.*

---

## Live Demo Script (2.0 min — Exact Order)

Follow these 7 steps in exact order on the Android emulator/device:

1. **Login (15 s)**: Open SuvaMove on `LoginScreen`, sign in with the pre-seeded demo account, and land on `HomeShell` (`Body Map` tab).
   - *Say*: "Signing in loads our local Drift data and starts background sync."
2. **Body Map -> Neck Pain Log (20 s)**: Tap the **Neck** zone on `SuvaBodyMap`, tap **Log**, set pain slider to `6`, select **Tight** + **Long sitting** trigger, and tap **Save entry**.
   - *Say*: "Tapping Neck opens the zone card; logging saves immediately to SQLite with zero network wait."
3. **Guided Session with Voice On (25 s)**: Tap **Start** on the suggested routine card (or open a one-sided neck routine), toggle **Voice guidance** ON on Pre-check, tap **Begin**, let it speak the step and `"Left side"`, then pause/close back.
   - *Say*: "Voice guidance speaks the step and splits one-sided stretches into Left and Right halves."
4. **Airplane Mode -> Edit Routine Offline (20 s)**: Enable **Airplane mode** on the emulator, switch to **Routines** -> **My routines** (or duplicate/edit a custom routine), change a step duration, and tap **Save**. Notice the sync chip shows **Offline** / **Pending**.
   - *Say*: "With Airplane mode on, the routine edit still succeeds offline and is queued as pending."
5. **Reconnect -> Sync Chip to Synced (15 s)**: Disable **Airplane mode** (or tap the `SuvaSyncChip`), and watch the chip transition from **Pending/Syncing** to **Synced**.
   - *Say*: "As soon as connectivity returns, `ConnectivityPlusChecker` triggers `SyncService` and pushes the pending change."
6. **Break Planner Notification (10 s)**: Switch to **Breaks** tab, show the **Next break** card (linked routine name + **Skip today**), and trigger the debug test notification (or show the scheduled break notification with **Start now** / **Snooze 10 min**).
   - *Say*: "Break alerts support Start now and a 10-minute background Snooze."
7. **Insights Chart & Calendar (15 s)**: Switch to **Insights** tab, show the 7-day `TrendCard` (toggle **View as table** briefly), scroll to **This week** recap, `SuvaPainCalendar` (tap a day to show the bottom sheet), and **Common triggers**.
   - *Say*: "Insights combines the 7-day trend, accessible table view, interactive pain calendar, and cautious trigger patterns."

---

## Code Walkthrough Script (1.5 min — 3 Files)

### 1. `SuvaBodyMap` (`lib/core/widgets/suva_body_map/suva_body_map.dart`) — 30 s
- **What to point at**:
  - `InteractiveViewer` + `TransformationController` (`_zoomController`, `1x–2.5x` zoom/pan).
  - `_handleTapUp` / hit-test helper converting `localPosition` (`dx * BodyMapPaths.canvasWidth / width`, `dy * BodyMapPaths.canvasHeight / height`) and checking `Path.contains(point)` against `BodyMapPaths`.
  - `Semantics` wrapper per zone and Front/Back flip animation respecting `MediaQuery.disableAnimationsOf(context)`.
- **What to say**: *"SuvaBodyMap renders vector SVG paths from `BodyMapPaths`. Because taps are mapped into the canvas coordinate space inside `InteractiveViewer`, hit-testing stays accurate even when zoomed in 2.5x, and each zone exposes accessible Semantics."*

### 2. `SyncService` (`lib/data/sync/sync_service.dart`) — 30 s
- **What to point at**:
  - `backoffSeconds = [2, 4, 8, 16, 32]` and `maxPushAttempts = 5`.
  - `_pushCollection` (checks `currentUpdatedAt == beforeUpdatedAt` before `markSynced` so mid-sync edits aren't overwritten, and exits early on `NetworkFailure` / `UnauthorizedFailure`).
  - `_pullCollection` + `SyncTrigger` (`onConnectivityChanged`, 2s write debounce, 15-min periodic sync, and `last-write-wins` via `upsertFromRemote`).
- **What to say**: *"SyncService pushes pending local rows first with exponential backoff, guards against overwriting concurrent edits using `updatedAt`, and pulls remote changes incrementally using `:runQuery` and last-write-wins."*

### 3. `FirestoreRestClient` & `RemoteCollection` (`lib/data/remote/firestore_rest_client.dart`, `lib/data/remote/remote_collection.dart`) — 30 s
- **What to point at**:
  - `FirestoreRestClient` Dio `Interceptor`: attaches `Authorization: Bearer <token>` on `onRequest` and calls `getIdToken(forceRefresh: true)` on `401` in `onError`.
  - `RemoteCollection.upsert` (`PATCH /users/{uid}/{collection}/{docId}?updateMask.fieldPaths=...`), `listChangedSince` (`POST /users/{uid}:runQuery`), and `FirestoreValueCodec.encodeFields`.
- **What to say**: *"Instead of the heavy Firestore SDK, `FirestoreRestClient` uses Dio with automatic 401 Bearer token refresh, and `RemoteCollection` maps Drift rows to Firestore REST typed JSON via `FirestoreValueCodec`."*

---

## Pre-Demo Checklist

- [ ] **Test account with sample data**: Signed in with seeded presets, ≥ 7 days of pain entries (including trigger tags for `Common triggers`), and completed sessions so `Insights`, `For you`, and `Recently used` are populated.
- [ ] **Airplane-mode toggle location**: Quick Settings tile or `adb` toggle ready to switch offline/online in 1–2 seconds.
- [ ] **Volume up & TTS verified**: Emulator/device media volume turned up and Android TTS engine tested (no `"Voice guidance is unavailable"` hint).
- [ ] **Notifications allowed**: `POST_NOTIFICATIONS` granted on Android 13+ (permission banner not blocking).
- [ ] **Dark mode ready**: Profile -> Appearance tested in both Light and Dark themes if asked to show theme switching.
- [ ] **Battery saver off**: Disabled on device/emulator so local notifications and background snooze are not throttled.
- [ ] **Screen recording running**: Backup screen recording active (or pre-recorded fallback video ready).

---

## 60-Second Backup Plan (If Emulator, Voice, or Network Fails)

1. **If the emulator freezes or won't launch**: Switch immediately to the pre-recorded 90-second demo video while narrating the exact 7 steps, then open VS Code for the 3-file code walkthrough.
2. **If TTS voice is silent on the emulator**: Point out the built-in `"Voice guidance is unavailable on this device"` graceful fallback banner and read the spoken cues aloud (`"Side Neck Tilt..."`, `"Switch sides"`, `"Well done"`), showing `TtsService` tests in `session_voice_e5_test.dart`.
3. **If Wi-Fi / Firebase network fails**: Lean into SuvaMove's offline-first design—demonstrate creating/editing pain logs and routines in `Offline` state, show the `Pending` sync chip and `SyncService` backoff logic in `sync_service_test.dart`, and explain that changes flush automatically once connectivity returns.

---

## 8 Likely Examiner Questions & Short, Honest Answers

1. **Why did you use Firestore REST instead of the official `cloud_firestore` SDK?**
   - Using `dio` + Firestore REST keeps the local SQLite (Drift) database as the single source of truth without running two competing offline caches, gives us explicit control over exponential backoff and `updateMask` upserts, and makes the entire network layer 100% unit-testable with mocked HTTP responses.
2. **How are sync conflicts resolved?**
   - Last-write-wins (LWW) using UTC `updatedAt` timestamps: during pull, `upsertFromRemote` only overwrites a local row if `remote.updatedAt.isAfter(existing.updatedAt)`. During push, `SyncService` re-checks `updatedAt` after the `PATCH` succeeds so an edit made mid-request stays `pending` instead of being marked `synced`.
3. **What happens offline when a Firebase ID token expires?**
   - Offline operations never touch the network, so reading, logging, sessions, and scheduling continue normally. When connectivity returns and `FirestoreRestClient` gets a `401`, its Dio interceptor calls `authDataSource.getIdToken(forceRefresh: true)` and retries the request; if refresh fails because the user must re-authenticate, `SyncService` stops pushing and surfaces `UnauthorizedFailure`.
4. **Why did you choose Riverpod over Bloc or Provider?**
   - Riverpod is compile-safe, does not require `BuildContext` to read or compose providers, makes combining multiple Drift streams with filter state (`filteredRoutinesProvider`, `insightsSummaryProvider`) concise, and lets tests override repositories, clocks, and `NotificationGateway` cleanly via `ProviderScope`.
5. **How does the body map hit-testing work, especially when zoomed?**
   - `SuvaBodyMap` draws anatomical zones from SVG path data (`BodyMapPaths`) inside an `InteractiveViewer`. On tap, `localPosition` (already transformed into child coordinates by `InteractiveViewer`) is scaled to the `BodyMapPaths` reference canvas and tested with `Path.contains(point)` to select the exact zone.
6. **How is data isolation between users guaranteed?**
   - Locally, every user-owned table stores `userId` and DAOs filter queries by the signed-in UID, and `AppDatabase.deleteAllForUser(uid)` wipes local user rows on account deletion. Remotely, `RemoteCollection` scopes all paths under `/users/{uid}/{collection}`, enforced by Firebase Auth ID tokens.
7. **What are the current limitations of SuvaMove?**
   - It is currently Android-only (iOS notification/audio/build setup is untested), some Android emulators lack an active TTS voice engine, and background `"Snooze 10 min"` delivery depends on Android background isolate execution and device battery-saver policies.
8. **What would you add next if you had more time?**
   - Cross-platform iOS support and testing, Health Connect integration for automatic sitting/step context, multi-language voice guidance, and a longitudinal user study evaluated with the System Usability Scale (SUS).
