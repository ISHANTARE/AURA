# Decisions

Why AURA is the way it is, which decisions the code no longer follows, and which ones are still open.

## What AURA is for

The idea dates from July 2026. The author missed a placement interview because the details were spread over memory, a screenshot and a roommate. The answer was one button: tap, speak, and the phone takes care of the rest.

- **First user:** the author, a student juggling college, exam preparation, projects and personal life. After that, any student or professional.
- **Main situation:** you see something on the screen, tap the orb, say it, and carry on. This is why capture opens over the current app and covers only part of it.
- **Out of scope for version 1:** reading other apps' messages, calendar sync, cloud backup, several users, desktop.
- **Condition the author set for a public release:** 14 days of daily use, with a written log of at least 20 annoyances. There is no record that this happened.

### Principles

1. Private: no analytics or tracking.
2. Works offline.
3. Voice first, with typing always available.
4. AI suggests, the user approves.
5. Workspaces instead of one mixed list.
6. AURA's own database is the source of truth.
7. Simple, with a quality feel.

## Architecture decisions

Dated 23 to 25 July 2026. The numbers are cited in code comments, so do not reuse or change them.

| ADR | Decision | Reason | Followed today? |
|---|---|---|---|
| 001 | AURA's database is the source of truth. Calendars may only be sync targets | Own fields, offline use, privacy | Yes. No sync exists |
| 002 | Offline first. Cloud is optional and later | Poor connections, privacy | Yes. Speech recognition may still need a network |
| 003 | Voice first, typing always available | Fastest way to capture context | Yes |
| 004 | AI never creates, changes or deletes anything without a confirmation | Trust: an assistant, not an autopilot | **No.** Confident results are saved without asking (K-50), and offline captures are saved first and announced later (K-53). Deletions still ask |
| 005 | Every item belongs to exactly one workspace | Keeps contexts apart | **Partly.** The column may be empty, and voice alarms and subtasks have no workspace |
| 006 | Flutter, Drift, Android speech recognition, Gemini's free tier, no backend | Free, no server to run, good with Indian English | Yes. The default Gemini model changes whenever Google retires one |
| 007 | Workspaces are created from speech when needed | Contexts change every semester | Yes |
| 008 | Sharing into AURA is a main way in, and everything shared can be searched | Deadlines often arrive as screenshots | **Partly.** Text from images is searchable. PDFs, audio and video are not read (K-56) |
| 009 | Respect Do Not Disturb, then show one summary of what was missed | A reminder you never saw is worse than none | **Mostly not** (K-65) |
| 010 | Text recognition on the phone. Links are read and summarised | Free, private, offline | **Partly.** Links give only a title and description |
| 011 | Flutter everywhere, with a thin native layer | One codebase | Yes, though Android only |
| 012 | Lucide icons only, no emoji | Emoji look different on every brand | Almost. Four Material icons remain |
| 013 | No sample data. The first launch is empty | A clean start | Yes |

### Made later, never recorded

| Decision | Reason |
|---|---|
| Users bring their own AI key, through one OpenAI-style client | No server and no cost for the author. One client covers every provider |
| `USE_EXACT_ALARM` was removed | Google allows it only for alarm, timer and calendar apps |
| Soft dark design instead of the hard-edged one | Not written down |
| Saving without asking at a confidence of 0.90 | A code comment calls it a "frictionless voice OS". It contradicts ADR-004 |
| MIT licence instead of a proprietary one, 15 December 2026 | Not written down |

## Open decisions

Only the owner can settle these. The first group blocks work.

| # | Question | Why it matters | Suggestion |
|---|---|---|---|
| 1 | Is AURA a real alarm clock? | Decides whether to build a ringing screen or rename the feature (K-10) | Yes, if alarms stay as a main tab |
| 2 | MIT or proprietary? | The repository is public, and MIT lets anyone publish a copy. Copies already taken stay MIT whatever you choose now | Decide before release, then make every file agree |
| 3 | App name and package name? | Permanent after the first upload | See [play-store-release.md](play-store-release.md#decide-before-the-first-upload) |
| 4 | Ask before saving, or save and offer Undo? | ADR-004 against the current behaviour | Save with a visible Undo, for creations only |
| 5 | Is use without an AI key supported? | Today it gives wrong times (K-33), and every new user starts there | Yes, but keep it simple and leave unclear dates empty |
| 6 | Must the orb always be on? | Google will question it, and it uses memory and battery | Make it optional and off until the user turns it on |
| 7 | Privacy contact address, and how long deleted items are kept? | The policy cannot be published without them | A dedicated address, and 30 days |
| 8 | Should Android back up user data to Google? | It happens today by default (K-42) | Yes for items, never for the key, and say so in the policy |
| 9 | What happens to the items of a deleted workspace? | Today they are deleted without a warning (K-32) | Ask: move or delete |
| 10 | Trash, or Undo only? | The app mentions a trash that does not exist (K-88) | Undo, plus automatic removal |
| 11 | Does completing a repeating item end one day or the whole series? | The code does both in different places | One day |
| 12 | Is light mode part of the first release? | It needs work on 17 files (K-101) | Leave it out at first |
| 13 | Did anyone outside the team ever install a July 2026 build? | If not, the old database upgrade code can go (K-85) | |

## Why some code looks odd

Leave these alone unless you know the reason has gone. Database, engine and channel notes are in the pages on [architecture](architecture.md), [the database](database.md#connections) and [Android](android-native.md#choices-that-look-odd-but-are-deliberate).

- **`SecretStore` uses a bare `catch`.** `MissingPluginException` slips past `on Exception` in some engines.
- **Voice languages are a fixed list.** Asking the phone for its list was unreliable across devices.
- **`permission_handler` checks the exact-alarm state,** because version 17 of the notification plugin does not report it well.
- **`watchTodayFocus(now)` takes the time as an argument.** Database streams do not notice that the clock has moved on.
- **The network is checked at the moment of use,** never from a saved value.
- **IDs from notification buttons must match a strict pattern** before use, because they pass through storage outside the database.
- **Workspace categories contain no personal words** such as the author's college. A test enforces it.

## Targets

Set in July 2026 and never measured: cold start under 2 seconds, orb tap to listening under 0.5 seconds, end of speech to confirmation under 3 seconds, database write under 0.1 seconds, text recognition under 2 seconds.

## Lessons

| Lesson | From |
|---|---|
| **Old documentation was trusted after a rewrite.** The previous docs described the version before the August rebuild, so they said reminders worked when the rebuild had broken them | K-40, and the reminder receivers restored in December 2026 |
| **An audit that reads only code and test results can miss everything that matters.** The October audit reported 81 passing tests and a "conditional beta" while no reminder could arrive | K-140 |
| **A provider that is created lazily but never read never runs.** The offline queue once never started for this reason | August audit |
| **Silent fallbacks hide broken settings.** Show configuration errors | August audit |
| **Large mixed commits hide damage.** `22d3fd0` fixed many things and broke the build and the notification buttons | K-143 |

## Where the old documents are

This set replaced `overhaul-docs/` and `Audit/` in December 2026. They remain in git history:

| Documents | Command |
|---|---|
| Overhaul docs, October audit | `git show 5cae9f7:overhaul-docs/<file>`, `git show 5cae9f7:Audit/<file>` |
| Original vision, requirements, decisions, wireframes, August audit | `git show 8c5e95d^:docs/<file>`, or the `Ver2` branch |
| Threat model, screen mock-ups | `git show 22d3fd0^:docs/security_threat_model.md`, `git show 22d3fd0^:aura-visuals/<file>` |

Some code comments still cite deleted files, sprints or audit numbers, such as `03_UX/design_system.md`, "Sprint 8" and "REL-04". Remove them when you edit those files. References to ADR-004 and ADR-012 are valid again, except in the unused `floating_orb.dart`.

Codes like "PRD F-07" are feature numbers from the first requirements: 01 orb, 02 voice capture, 03 confirmation, 04 tasks, 05 events, 06 workspaces, 07 reminders, 08 Do Not Disturb, 09 sharing, 10 briefing, 11 nudges, 12 recurring items, 13 timeline, 14 search, 15 onboarding, 16 settings, 17 design.
