# AURA documentation

Written on 24 December 2026 from a full read of the code at commit `5cae9f7` (branch `Ver3`, version 2.1.1+3). It replaces `overhaul-docs/` and `Audit/`, which described an older version of the app.

## Where to start

| You want to | Read |
|---|---|
| Know what is broken and what to fix first | [known-issues.md](known-issues.md) |
| Set up, build and test the project | [development.md](development.md) |
| Get the app onto Google Play | [play-store-release.md](play-store-release.md) |
| Understand how the app is built | [architecture.md](architecture.md) |

## All pages

| Page | Contents |
|---|---|
| [architecture.md](architecture.md) | Engines, code layout, startup, navigation, storage, dependencies |
| [database.md](database.md) | Tables, relationships, migrations, traps |
| [capture-and-ai.md](capture-and-ai.md) | Voice, AI requests, saving, offline queue, sharing |
| [reminders-and-notifications.md](reminders-and-notifications.md) | Scheduling, alarms, recurrence, snooze, briefing |
| [android-native.md](android-native.md) | Kotlin code, permissions, floating orb, channel contract |
| [features.md](features.md) | Every screen: what works and what is missing |
| [design-system.md](design-system.md) | Colours, type, spacing, accessibility |
| [development.md](development.md) | Setup, checks, tests, CI, release build, device test list |
| [code-standards.md](code-standards.md) | Target standards, gaps, dead code |
| [known-issues.md](known-issues.md) | Every known problem, with an ID and a location |
| [play-store-release.md](play-store-release.md) | Requirements, timeline, forms, upgrades |
| [decisions.md](decisions.md) | Purpose, past decisions, open decisions, lessons |

## Keeping it correct

- These pages describe what the code **does**, not what it should do. Anything designed but broken carries an issue ID such as (K-10).
- Change the page in the same commit as the code.
- When you fix an issue, remove it from [known-issues.md](known-issues.md), remove its ID from the other pages, and add a line to the [changelog](../CHANGELOG.md). Never reuse an ID.
- Line numbers refer to commit `5cae9f7` and will drift. Trust the file and the description first.
- Do not write that something works until you have seen it work on a phone. Nothing here was tested on one.
