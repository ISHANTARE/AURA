# Architecture

AURA is a Flutter app for Android with a thin Kotlin layer. There is no backend. All data lives in a SQLite database on the phone, and the only outside service is the AI provider the user configures.

This page explains how the parts fit together. Known defects are marked with their ID from [known-issues.md](known-issues.md), for example (K-10).

## Overview

```mermaid
flowchart TB
  subgraph Android["One Android process"]
    subgraph Native["Kotlin"]
      MA[MainActivity]
      CA[AuraCaptureActivity]
      SA[AuraShareActivity]
      OS[AuraOverlayService<br/>floating orb]
      TS[AuraTileService]
      BR[AuraBootReceiver]
    end
    subgraph Engines["Flutter engines, each runs the same main()"]
      ME["Main engine<br/>route /"]
      CE["Capture engine<br/>route /capture-overlay"]
      SE["Share engine<br/>route /share"]
    end
    DB[(aura.db<br/>SQLite via Drift)]
  end
  LLM[AI provider chosen by the user]

  MA --> ME
  MA -. pre-warms .-> CE
  OS -- tap --> CA
  TS --> CA
  CA --> CE
  SA --> SE
  BR --> OS
  ME --> DB
  CE --> DB
  SE --> DB
  CE --> LLM
  ME --> LLM
```

## The three engines

A Flutter engine is a separate Dart isolate with its own memory. AURA can run three at once so that voice capture and sharing can open over another app.

| Engine | Started by | First route | Lifetime | Runs the startup jobs? |
|---|---|---|---|---|
| Main | `MainActivity` | `/` | With the activity | Yes |
| Capture | Pre-warmed by `MainActivity` on each launch, or created by `AuraCaptureActivity` if missing. Cached as `capture_engine_id` | `/capture-overlay` | Until the process dies | No |
| Share | A new one for each `AuraShareActivity` | `/share` | With the activity | Yes, by accident (K-51) |

Every engine calls the same `main()` in [lib/main.dart](../lib/main.dart). They differ only by first route.

What this means in practice:

- **Nothing in Dart memory is shared.** Each engine has its own Riverpod container, singletons, database connection and `SharedPreferences` cache.
- **Drift streams only see writes made through their own connection.** An item saved from the orb would not show up in the open main app, so `AuraApp` calls `AppDatabase.refreshFromDisk()` each time it returns to the front, which makes every query run again.
- **Call `prefs.reload()`** before reading a preference that another engine or isolate may have written.
- **A static flag is not a lock across engines.** Two engines can process the offline queue at the same time (K-52).

## Code layout

```
lib/
  main.dart          Entry point for every engine
  app.dart           Root widget, startup jobs, notification taps
  core/              Config, constants, providers, router, security, theme, shared widgets
  database/          Drift database, 11 tables, 6 DAOs
  features/
    alarms/          Alarm list and editor
    capture/         Voice capture, AI, offline queue, share target
    home/            Daily cockpit, morning briefing, nudges
    notes/           Notes list
    onboarding/      First-run slides
    reminders/       Scheduling, notifications, recurrence, snooze
    settings/        Settings, export, reset
    tasks/           Item detail, manual entry, subtasks, search
    workspaces/      Workspace list and detail
  platform/          Dart side of the platform channels
android/app/src/main/kotlin/com/aura/aura/
                     Eight Kotlin files, see android-native.md
```

Each feature follows `presentation / domain / data` folders where it has enough code to need them. `features/briefing` and `features/share` are empty; that code lives in `home` and `capture`.

Size at commit `5cae9f7`: about 22,100 lines of hand-written Dart, 1,370 of Kotlin and 1,980 of tests.

### Do the layers hold?

Only partly. The folders suggest clean architecture, but the imports do not follow it:

- Six widget files use the database directly, although `app_database.dart` says widgets must never do that.
- Seven files in `domain/` import the data layer, and twelve import Flutter, Riverpod, Drift, preferences or a plugin.
- `core/providers/providers.dart` imports features, and the DAOs import it back. This forms a 13-file import cycle.
- `app_router.dart` imports every screen, and the screens import it for the `Routes` constants. This forms a 19-file cycle.

[code-standards.md](code-standards.md) describes the target and how to get there.

## Startup

`main()` in every engine:

1. Initialises Flutter bindings.
2. Tries to load `.env`. This always fails silently, because the file is not a bundled asset (K-86).
3. Waits for the API key migration and the notification setup, for up to 8 seconds. Nothing is drawn until this ends.
4. Registers a callback for after the first frame that requests notification and exact-alarm permission. On Android 14 and later this opens a system settings page on every cold start until exact alarms are allowed (K-13).
5. Runs `ProviderScope(AuraApp)`.

`AuraApp` then, after its first frame and only if the first route is not `/capture-overlay`:

1. Starts the Do Not Disturb listener and the offline queue processor.
2. Starts the orb if the overlay permission is granted.
3. Runs the app-active jobs below.

### App-active jobs

`_onAppActive()` in [lib/app.dart](../lib/app.dart) runs after the first frame and on every resume. Each step is wrapped so that one failure does not stop the rest.

1. Apply actions tapped on notifications while the app was closed.
2. At the same time: schedule the morning briefing, reset recurring items, send a nudge, send the overdue summary.
3. Resynchronise all reminders with Android.

These jobs run only when the app is opened. There is no WorkManager job or other background scheduler.

## State management

Riverpod 2.x with hand-written providers (`StateNotifierProvider`, `StreamProvider`, `Provider`). There is no Riverpod code generation.

| Group | Providers | Where |
|---|---|---|
| Database | `databaseProvider`, one provider per DAO | `core/providers/providers.dart` |
| Item streams | `allActiveItemsProvider`, `urgentItemsProvider`, `alarmsListProvider`, `notesListProvider`, `todayFocusItemsProvider`, `quickStatsProvider` | same |
| Clock | `dayRefreshProvider`: ticks at midnight and catches up on resume | `core/providers/clock_providers.dart` |
| Home | `selectedDateProvider`, `selectedDayFilterProvider`, `todayStatsProvider`, `overdueItemsProvider`, `dayAgendaProvider` | `features/home` |
| Capture | `captureProvider` (the state machine), `offlineQueueProcessorProvider` | `features/capture` |
| Reminders | `reminderSchedulingServiceProvider` | `features/reminders` |
| Theme | `themeAccentProvider`, `themeModeProvider` | `core/theme` |
| Navigation | `appRouterProvider`, `onboardingGateProvider` | `core/router` |

## Navigation

GoRouter, defined in [lib/core/router/app_router.dart](../lib/core/router/app_router.dart).

| Path | Screen | Bottom bar | Opened from |
|---|---|---|---|
| `/` | Home | Yes | Launch, tab |
| `/alarms` | Alarms | Yes | Tab |
| `/workspaces` | Workspace list | Yes | Tab |
| `/notes` | Notes | Yes | Tab |
| `/settings` | Settings | Yes | Tab, Home header |
| `/workspace/:id` | Workspace detail | No | Workspace list |
| `/task/:id` | Item detail (tasks, events, alarms, notes) | No | Lists, search, notification tap |
| `/search` | Search | No | Home |
| `/briefing` | Morning briefing | No | Briefing and overdue notifications only |
| `/onboarding` | Onboarding | No | First run, after a reset |
| `/capture-overlay` | Voice capture | No | First route of the capture engine |
| `/share` | Share target | No | First route of the share engine |
| `/reminders` | Reminder list | No | Nothing links here (K-74) |

**Onboarding gate.** Until the preference `onboarding_complete` is true, every route except `/onboarding`, `/share` and `/capture-overlay` redirects to onboarding.

**Notification payloads** use this grammar: `item:<id>`, `alarm:<id>`, `route:<path>`. A bare ID is still accepted for old schedules.

## Persistence

| Store | Contents |
|---|---|
| `aura.db` in the app documents folder | All user data. See [database.md](database.md) |
| `flutter_secure_storage` | The AI API key, under `aura.llm.api_key` |
| `SharedPreferences` | Settings, theme, onboarding state, once-a-day guards |
| Native preferences `aura_orb_prefs` | Orb position and `orb_enabled` |
| `<documents>/shared_media/` | Files saved from the share sheet |
| `<documents>/aura_export_*.json` | JSON exports, never cleaned up |
| App cache | Files being shared, and the last share payload |

## Main dependencies

Versions are those in `pubspec.lock`.

| Purpose | Package |
|---|---|
| State | `flutter_riverpod` 2.6.1 |
| Navigation | `go_router` 14.8.1 |
| Database | `drift` 2.31.0, `sqlite3_flutter_libs` 0.5.42 |
| Notifications | `flutter_local_notifications` 17.2.4, `timezone` 0.9.4, `flutter_timezone` 3.0.1 |
| Network | `http` 1.6.0, `connectivity_plus` 6.1.5 |
| OCR | `google_mlkit_text_recognition` 0.13.1 |
| Secrets | `flutter_secure_storage` 9.2.4 |
| Permissions | `permission_handler` 11.4.0 |
| Sharing | `share_plus` 10.1.4 |
| Look | `google_fonts` 6.3.2, `lucide_icons` 0.257.0 |

`lucide_icons` is abandoned and will not compile on Flutter 3.44 or later. `sqlite3_flutter_libs` has reached end of life. The upgrade path is in [play-store-release.md](play-store-release.md#toolchain-and-packages).
