# Architecture

AURA is a Flutter app for Android with a thin Kotlin layer. There is no backend. Everything the user saves is in one SQLite database on the phone. The only outside services are the phone's speech service, the AI service the user sets up, and the website of a shared link.

```mermaid
flowchart TB
  subgraph Native["Kotlin"]
    MA[MainActivity]
    CA[CaptureActivity]
    SA[ShareActivity]
    AL["Alerts<br/>AlertScheduler, AlarmRingService"]
    BW[BackgroundWork]
    ORB[OrbService, tile, shortcut]
  end
  subgraph Dart["Dart, one engine for each entry point"]
    M["main()<br/>the app"]
    C["captureMain()<br/>capture sheet"]
    S["shareMain()<br/>share page"]
    B["backgroundMain()<br/>no screen"]
  end
  DB[(aura.db)]
  MA --> M
  CA --> C
  SA --> S
  BW --> B
  ORB --> CA
  AL --> BW
  M & C & S & B --> DB
  M & C & S & B -- complete plan --> AL
```

## Four entry points

A Flutter engine is a separate Dart world with its own memory. Android starts one of four functions in [main.dart](../lib/main.dart), each in an engine of its own.

| Function | Started by | Shows | Lifetime |
|---|---|---|---|
| `main` | `MainActivity` | `AuraApp` | With the activity |
| `captureMain` | `CaptureActivity`: floating button, tile, app shortcut | `SheetApp` with the capture sheet | With the activity. While the floating button is on, the engine stays alive so that the sheet opens at once |
| `shareMain` | `ShareActivity` | `SheetApp` with the share page | With the activity |
| `backgroundMain` | `BackgroundWork` | Nothing | Until the work is done, 30 seconds at most |

What this means in practice:

- **Nothing in Dart memory is shared.** Each engine has its own providers, its own database connection and its own copy of the preferences. Call `prefs.reload()` before reading a setting that another engine may have changed.
- **Live queries see only changes made through their own connection.** The app calls `AppDatabase.refreshFromDisk()` when it comes to the front.
- **A flag in memory is no lock between engines.** Use the database. `OfflineQueueDao.claimNext` shows how.
- **A release build removes functions that nothing in Dart calls.** Entry points need `@pragma('vm:entry-point')`. A test checks it.

## Folders

```
lib/
  main.dart        The four entry points
  app.dart         The app: start-up, catching up, notification taps
  sheet_app.dart   The small app over other apps
  core/            Settings, navigation, theme, time, key storage, shared widgets
  database/        Tables, DAOs, migrations
  features/        One folder for each part of the app
    items/         Tasks, events, alarms and notes: rules, service, screens
    capture/       Speaking and typing, reading sentences, AI, waiting captures
    reminders/     Planning alerts and handing them to Android
    share/         Share to AURA
    home/ alarms/ notes/ workspaces/ search/ settings/ onboarding/
android/app/src/main/kotlin/com/aura/aura/
  alerts/ capture/ share/   See android-native.md
```

Inside a feature, `presentation` holds screens, `domain` holds rules and services, and `data` talks to the outside.

## One owner for each rule

This is the most important idea in the code. Each question is answered in one place, and everything else asks there.

| Question | Owner |
|---|---|
| When is an item due, is it late, when does it ring next? | [item_time.dart](../lib/features/items/domain/item_time.dart) |
| On which days does it repeat? | [recurrence.dart](../lib/features/items/domain/recurrence.dart) |
| How is an item created, changed, completed, snoozed or deleted? | [item_service.dart](../lib/features/items/domain/item_service.dart). Nothing else writes items |
| What notification comes when? | [alert_planner.dart](../lib/features/reminders/domain/alert_planner.dart) |
| What belongs to a day on Home? | [agenda.dart](../lib/features/home/domain/agenda.dart) |
| What did the user mean? | [capture_reader.dart](../lib/features/capture/data/capture_reader.dart), [local_parser.dart](../lib/features/capture/domain/local_parser.dart) |
| How are dates and times written? | [time_text.dart](../lib/core/time/time_text.dart) |
| Which colours and text styles exist? | [app_theme.dart](../lib/core/theme/app_theme.dart) |

The first, second, fourth and fifth are pure functions of their input, so they are tested without a phone.

`ItemService` runs each change in a transaction, plans the alerts again afterwards, and returns an `Undo`. A screen cannot forget half of it.

## Start-up

1. Preferences are loaded before the first frame, so that no screen waits for them.
2. The app opens Home, or onboarding on the first start.
3. If a notification started it, the app asks Android for the waiting screen (`takeRoute`) and opens it.
4. It catches up, which it repeats each time it comes to the front: buttons pressed on notifications, changes by other engines, a new time zone, a new alert plan, captures that waited for a connection.
5. It removes items deleted more than 30 days ago, and files that belong to nothing.

Each step is guarded, so that one failure does not stop the others.

## Navigation

GoRouter, in [router.dart](../lib/core/navigation/router.dart).

| Path | Screen |
|---|---|
| `/`, `/alarms`, `/workspaces`, `/notes` | The four tabs, inside `AppShell` with the microphone button |
| `/item/:id` | One task, event, alarm or note |
| `/new?type=&day=&workspace=` | A new item |
| `/workspace/:id` | One workspace |
| `/search`, `/settings`, `/settings/ai`, `/settings/privacy`, `/onboarding` | |

**From outside.** Notifications open screens through `openRoute`. It accepts only tabs, items and settings.

**Unsaved input.** A page that may hold some is wrapped in [`LeaveGuard`](../lib/core/navigation/leave_guard.dart). Back asks it, and so does a notification that leads elsewhere. A question that is open already is answered first. Close such pages with `closePage`, which ignores a second tap.

## State

Riverpod with hand-written providers. App-wide ones are in [providers.dart](../lib/core/providers.dart) and [app_settings.dart](../lib/core/settings/app_settings.dart). The rest are next to the screen that uses them.

- Lists come from database streams. After a change nothing has to be refreshed by hand.
- `nowProvider` in [clock.dart](../lib/core/time/clock.dart) changes every minute, so that screens follow the time.
- A capture is one `sealed` state, see [capture-and-ai.md](capture-and-ai.md#the-steps).

## Where things are stored

| Store | Contents |
|---|---|
| `aura.db` | Everything the user saved. See [database.md](database.md) |
| Encrypted preferences | One API key for each AI server |
| Preferences | Settings and the consent |
| `shared_media/` | Files shared to AURA |
| Native preferences `aura_alerts` | The alert plan, readable before the first unlock |
| Native preferences `aura_orb_prefs` | The floating button: on or off, colour, place |

## Errors

- What the user can act on is said in plain words: `AiException`, `BackupException` and `SecretStoreException` carry a text for the user.
- Buttons run through `attempt` or `changeWithUndo` in [feedback.dart](../lib/core/widgets/feedback.dart), which say so when something fails.
- Everything else goes to the phone's log with `logFailure`. In a released app that is only the kind of the error, because its text can hold the user's words. Nothing is sent anywhere.

## Packages

| Purpose | Package |
|---|---|
| State, navigation | `flutter_riverpod`, `go_router` |
| Database | `drift`, `sqlite3`, `sqlite3_flutter_libs` |
| Network | `http`, `connectivity_plus`, `url_launcher` |
| Text in pictures | `google_mlkit_text_recognition` |
| Key storage, permissions | `flutter_secure_storage`, `permission_handler` |
| Dates | `intl`, `flutter_localizations` |

Notifications, alarms, speech, the floating button, sharing and files are AURA's own Kotlin code, not packages. The reasons are in [decisions.md](decisions.md).
