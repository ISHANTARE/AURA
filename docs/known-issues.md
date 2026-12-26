# Known issues

What is still open in version 2.2.0, as of 26 December 2026. What was fixed is in the [changelog](../CHANGELOG.md).

IDs are permanent. When an issue is fixed, move it to the changelog and do not reuse the number. The next free one is K-149.

## Blocks the release

| ID | Problem | Who |
|---|---|---|
| K-08 | The [privacy policy](../PRIVACY_POLICY.md) has no contact email and no date, and is not on a public web page. Google Play refuses an app without them | Owner |
| K-144 | The licence is unclear: MIT in `LICENSE`, "all rights reserved" in [aura_identity.dart](../lib/core/constants/aura_identity.dart), and the repository is public | Owner |
| K-129 | Google must approve the floating button's service and the alarms that fill the screen. The texts are in [play-store-release.md](play-store-release.md) | Owner |

The steps to the store are in [play-store-release.md](play-store-release.md), the questions for the owner in [decisions.md](decisions.md#open-for-the-owner).

## Not tried on a phone yet

One phone was used, a Samsung with Android 11. On it these worked: reminders and the morning summary without the app, alarms over the locked screen, Stop and Snooze, an alarm that goes on after a crash, sharing, workspaces, search, export and import. Most of it was tried in the release build, which ran for a day. Everything in this list is only checked by tests or by reading:

- Android 12 and later, which have stricter rules for alarms, services and full-screen alerts.
- Phones that save battery strictly.
- Speaking. It needs the owner's agreement in the app, because the sound goes to the phone's speech service.
- Every AI service with a real key.
- Do Not Disturb, a restart of the phone, another time zone, the floating button, the tile and the shortcut. They need settings of the phone, which belong to its owner.
- The backup ring, which starts when Android refuses to let the alarm ring in the usual way.
- A screen reader. Tests check that everything that can be tapped has a name.

## Open

| ID | Level | Problem | Where |
|---|---|---|---|
| K-103 | Medium | English only. Sentences in other languages need an AI key | whole app |
| K-89 | Medium | No crash reports. Failures go to the phone's log. Google Play shows crashes of the published app | `main.dart` |
| K-141 | Medium | Many packages are one or more major versions behind. None has a known hole that touches AURA | `pubspec.yaml`, [plan](play-store-release.md) |
| K-147 | Small | NVIDIA's service is a trial that asks users not to send personal text. AURA warns before it is used | `ai_providers.dart` |
| K-148 | Small | A time that does not exist, on the night when the clocks go forward, comes one hour later | `recurrence.dart` |
| K-132 | Small | Another app can open AURA on one of its own pages. It cannot read or change anything | `MainActivity.kt` |
| K-85 | Small | Version 1 of the database, of July 2026, cannot be upgraded without loss. It was never in a store | `app_database.dart` |
| K-146 | Small | `aura_identity.dart` claims integrity checks that do not exist and holds a personal email address. Nothing uses it | `lib/core/constants/` |
| K-145 | Small | The pictures in `screenshots-by-ishan/` show an old version | |

## Limits by choice

- Words on the share page are gone if Android ends AURA while the page is open. The other app still has them.
- After ten minutes an alarm gives up and says that it was missed.
- The seven days of the week strip are narrower than 48 dp on small phones. A wider strip would not show a week.
