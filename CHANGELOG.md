# Changelog

Notable changes to AURA. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

Entries before 2.1.1 were rebuilt from git history in December 2026. No version was ever tagged. IDs such as K-02 come from the review of December 2026. The open ones are in [known issues](docs/known-issues.md), and the full list of that review is in git: `git show d440365:docs/known-issues.md`.

## [2.2.0] - not released yet

A rebuild of nearly the whole app on one tested core. Saved items, reminders and settings of older versions are taken over.

### Added
- **Alarms ring.** With sound and vibration until Stop or Snooze, over the locked screen, also right after a restart and without the app. Each alarm can have its own sound, and one that was interrupted goes on (K-10, K-23).
- AURA says so, when something is saved or moved whose reminder will not come because its time has passed.
- One day of something that repeats can be skipped.
- Undo for everything that is saved, completed, moved or deleted (K-31, K-50, K-104).
- Tasks can be typed in from anywhere, and everything about an item can be edited: time, end, repetition, reminders, priority, place, steps and files (K-35, K-108, K-109, K-110).
- Workspaces can be renamed, coloured, archived and deleted (K-106).
- Export with everything in it, and import (K-81).
- A question before the first voice capture. Until the user agrees, the microphone stays off and no text goes to an AI service (K-08).
- The privacy policy inside the app (K-08).
- Home and Settings say what stops reminders from coming on time (K-71).
- A light theme that is light everywhere, large text on every screen, names for screen readers on everything that can be tapped, and the phone's 24-hour setting (K-97 to K-101).

### Changed
- One place decides about items, one plans all reminders, and Kotlin delivers them without the app (K-12 to K-22, K-60 to K-75, K-83, K-142).
- Reminders follow the phone into another time zone. What was skipped on the way is delivered late, and says so.
- Every date shows its weekday. Past events are listed apart from what is open in a workspace.
- Sentences are read by a new reader. It invents nothing: if a word about time is left over, the user checks before it is saved (K-16, K-17, K-33, K-76).
- The first start is three pages and can be finished with its buttons (K-38).
- A capture without a connection is read at once if it names a time. Otherwise it waits, keeps the time at which it was said, and is never saved twice (K-29, K-30, K-52 to K-55).
- Sharing takes several files and keeps them as attachments (K-43, K-51, K-56, K-121).
- The floating button is off until it is switched on, remembers its place and colour, uses no memory while it is off, and can be turned off from its notification (K-41, K-122 to K-126, K-135).
- The app targets Android 16 (K-06), and a release without a signing key stops (K-07).
- The look stays what it was: Inter, framed cards, capitals, the glowing "A", thin line icons. The font is now part of the app, and nothing is downloaded for it (K-102). Faint grey text is lighter, and text on bright buttons is dark.
- Deleted items are removed for good after 30 days (K-88). Google's backup never contains the API key (K-42).
- Licence changed from proprietary to MIT (15 December 2026).
- All documentation was rewritten and is now in `docs/`.

### Fixed
- The release build works again (K-01), and so do reminders (K-02).
- The microphone no longer starts when the app is opened, and stops when the capture sheet closes (K-03, K-24 to K-28, K-79).
- AI: the right address, current models, honest messages, and a request can be cancelled (K-04, K-05, K-34, K-57, K-78, K-116).
- API keys are encrypted or not saved at all, each belongs to one service, and `http://` works only at home (K-58, K-59, K-131).
- Home changes at midnight, shows errors, and counts correctly (K-36, K-37, K-90 to K-96).
- The tile and the shortcuts work on Android 14 and later (K-40, K-120, K-127).
- Search says when there is more than it shows (K-113).
- "Delete everything" deletes everything (K-80), and old data survives an update (K-82, K-84).
- A fresh clone compiles, and CI covers the working branch, the release build and the Kotlin tests (K-09, K-140).

### Removed
- Screens that could not be reached or were always empty (K-74, K-107), settings without effect (K-111), "SYNCED" (K-105), `.env` support (K-86), and the library for 32-bit x86, which could not start.
- `overhaul-docs/` and `Audit/`, which described older versions.

## [2.1.1] - 2026-11-17

Build number 3. An earlier version of this file said build 4, but the number was never raised.

### Added
- Android network security configuration.
- Explanations before permission requests, and an onboarding page for the AI key.
- Typed errors for platform channels, on the Dart side.
- Privacy policy, and a GitHub Actions workflow.
- Vibration when the orb is tapped.

### Changed
- Release builds use `key.properties` when it exists.
- Notification actions are kept in a list instead of a single value.
- The capture screen recovers if its prepared engine is missing.
- The orb no longer crashes at boot on Android 12 and later.

### Fixed
- "Database is locked" errors when several parts of the app are open, and extra app cards in the recent apps list (12 September).

### Removed
- The `USE_EXACT_ALARM` permission.
- Old parallel folders and agent files.

### Known regressions
- The release build fails (K-01).
- MARK DONE and SNOOZE on notifications do nothing (K-11).
- Onboarding cannot be finished with its buttons (K-38).

## Rebuild "Ver3" - 2026-08-29 to 2026-09-08

### Added
- New home screen with a day picker, agenda and overdue list.
- New launcher icon and splash screen.
- Database indexes.

### Changed
- The app was rebuilt from an empty folder, and the earlier features were then restored.

### Known regressions
- Scheduled reminders no longer arrive (K-02).
- The Quick Settings tile crashes on Android 14 and later (K-40).

## [2.1.0] - 2026-08-23

### Added
- On 29 August: a light theme, sorting for alarms, a warning when exact alarms are off, the Quick Settings tile and launcher shortcuts.

### Fixed
- Most of the 25 problems found in the audit of 22 August. Among them: events losing their time and place, reminders not being scheduled, clashing notification IDs, and the API key stored as plain text.

## [2.0.0] - 2026-08-21

### Changed
- The project moved to the root of the repository.

## [1.0.0 to 1.3.0] - 2026-07-28

### Added
- Search, morning briefing, sharing, onboarding, settings and the floating orb.

## [0.1.0 to 0.9.0] - 2026-07-23 to 2026-07-27

### Added
- Idea, requirements and design, followed by voice capture, AI understanding, workspaces and reminders.
