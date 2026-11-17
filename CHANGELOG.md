# Changelog

All notable changes to the AURA project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [2.1.1+4] - 2026-11-02

### Added
- **Security & Network:** Android Network Security Config (`network_security_config.xml`) enforcing HTTPS with local emulator development exceptions.
- **Typed Platform Channel Errors:** Sealed class / enum `PlatformChannelError` for robust native Android bridge error handling.
- **Permission Rationale Dialogs:** User-friendly permission rationale modals for microphone, notifications, and floating overlay (`PermissionRationaleService`).
- **Privacy Policy:** Comprehensive on-device privacy guarantee and disclosure (`PRIVACY_POLICY.md`).
- **Continuous Integration:** GitHub Actions workflow running tests and static analysis on pushes and PRs (`.github/workflows/ci.yml`).
- **Haptic Feedback:** Tactile haptic feedback when tapping the floating orb assistant.

### Changed
- **Release Signing:** Updated `android/app/build.gradle.kts` to sign production releases using `key.properties` when configured.
- **Manifest Permissions:** Removed unnecessary `USE_EXACT_ALARM` permission, preserving `SCHEDULE_EXACT_ALARM` for general productivity compatibility.
- **Background Action Handling:** Migrated `pending_bg_action` from a fragile single-entry string to a concurrent action list queue in `SharedPreferences` to eliminate race conditions between multiple background actions.
- **Boot Lifecycle:** Added explicit handling for Android 12+ `ForegroundServiceStartNotAllowedException` in `AuraBootReceiver`.
- **Capture Activity Resiliency:** Added fallback engine recreation and logging when cached engine is missing in `AuraCaptureActivity`.

### Removed
- Removed dead parallel folders (`rebuild/`, ` -/`) and redundant agent metadata to unblock development velocity.

