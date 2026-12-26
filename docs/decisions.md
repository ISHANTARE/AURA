# Decisions

Why AURA is the way it is, and what is still open.

## What AURA is for

The idea dates from July 2026. The author missed a placement interview because the details were spread over memory, a screenshot and a roommate. The answer was one button: tap, speak, and the phone takes care of the rest.

- **First user:** a student who juggles college, exams, projects and personal life. After that, anyone.
- **Main situation:** you see something on the screen, tap the floating button, say it, and carry on.
- **Not part of version 1:** reading messages of other apps, calendar sync, cloud, several users, desktop.

### Principles

1. Private: no analytics, no tracking, no server.
2. Works without a connection.
3. Speaking first, typing always possible.
4. Nothing is guessed silently.
5. Workspaces instead of one mixed list.
6. Simple, with a quality feel.

## Decisions of July 2026

The numbers are permanent.

| ADR | Decision | Today |
|---|---|---|
| 001 | AURA's own database is the source of truth | Followed |
| 002 | Offline first, cloud later if at all | Followed. Speech may need a connection |
| 003 | Speaking first, typing always possible | Followed |
| 004 | AI changes nothing without a confirmation | **Replaced in December 2026,** see below |
| 005 | Every item belongs to one workspace | **Replaced.** An item may have none. Forcing one put things where nobody looked |
| 006 | Flutter, Drift, the phone's speech service, no backend | Followed |
| 007 | Workspaces can be created by speaking | Followed. AURA asks first |
| 008 | Sharing is a main way in, and what is shared can be searched | Followed for text and pictures. PDF and audio files are only attached |
| 009 | Respect Do Not Disturb, then show one summary | Followed |
| 010 | Text recognition on the phone | Followed. Of links, only the title is read |
| 011 | Flutter with a thin native layer | Followed. Alerts are native, see below |
| 012 | One icon set, no emoji | Followed, with Lucide. Its font is in the project, because the old package was abandoned |
| 013 | No sample data | Followed |

## Decisions of December 2026

| Decision | Reason | Who |
|---|---|---|
| Alarms ring like on a real alarm clock, until Stop or Snooze | An alarm that beeps once is worse than none | Owner |
| What AURA is sure about is saved at once, with Undo. Deleting by voice always asks | Fast, and nothing is lost | Owner |
| The look of the version before the rewrite, also on Home | It is what makes AURA look like AURA | Owner |
| Own Kotlin code for alerts instead of `flutter_local_notifications` | The package could not ring, lost alerts in several situations, and needed the app to be open for repeats | Rewrite |
| The complete alert plan is sent each time | Nothing to forget, and mistakes repair themselves | Rewrite |
| Users bring their own AI key, one for each server | No server and no cost. A key can never reach the wrong company | |
| `USE_EXACT_ALARM` is not used | Google allows it only for alarm, timer and calendar apps | |

These were **assumed** during the rewrite so that work could go on. Each is easy to change:

| Assumed | Where to change it |
|---|---|
| Deleted items are kept hidden for 30 days, then removed | `ItemService.keepDeleted`, privacy policy |
| Undo instead of a trash | |
| Completing a repeating item ends that day only | `ItemService.complete` |
| The floating button is off until it is switched on | `OrbStore` |
| Google's backup gets the items, but never the API key | `res/xml/data_extraction_rules.xml`, `backup_rules.xml`, privacy policy |
| Deleting a workspace asks what to do with its items | `workspace_screen.dart` |
| AURA works without an AI key and leaves unclear dates empty | `local_parser.dart` |
| Dark by default. Light, and "like the phone", can be chosen | `app_settings.dart` |

## Open, for the owner

| # | Question | Why it matters |
|---|---|---|
| 1 | Package name. `com.aura.aura` suggests that you own aura.com | It can never change after the first upload |
| 2 | App name. Play has many apps called Aura | Hard to find, and may be reported as confusing |
| 3 | MIT or proprietary? The repository is public | MIT lets anyone publish a copy. [aura_identity.dart](../lib/core/constants/aura_identity.dart) says who owns the code, and nothing uses it |
| 4 | Contact email and a public page for the privacy policy | Google Play refuses an app without them |
| 5 | Offer NVIDIA's service? | It is a trial that asks users not to send personal text. AURA warns about it (K-147) |

## Lessons

| Lesson | From |
|---|---|
| Old documentation was trusted after a rewrite. It said that reminders worked when they no longer did | December review |
| An audit that reads only code and test results can miss what matters. 81 tests passed while no reminder could arrive | October audit |
| Two halves in two languages drift apart. Now one test compares the names on both sides | Speech channel |
| Hiding a failure hides a broken setting. Say it | August audit |
| A rewrite may change how things work, but not how they look, unless the owner asks for it | The look had to be brought back |
| Large mixed commits hide damage | Commit `22d3fd0` |

## Older documents

They are in git history: `git show 5cae9f7:overhaul-docs/<file>`, `git show 5cae9f7:Audit/<file>`, and `git show 8c5e95d^:docs/<file>` for the first plans.
