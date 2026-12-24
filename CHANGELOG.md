# Changelog

Notable changes to AURA. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

Entries before 2.1.1 were rebuilt from git history in December 2026. No version was ever tagged. IDs such as K-02 refer to [known issues](docs/known-issues.md).

## [Unreleased]

### Changed
- Licence changed from proprietary to MIT (15 December 2026).
- All documentation rewritten to match the code. It is now in `docs/`.
- Privacy policy corrected and marked as a draft.
- README no longer calls the project proprietary, in line with the `LICENSE` file.

### Removed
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
