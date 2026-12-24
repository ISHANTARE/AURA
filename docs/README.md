# AURA documentation

For version 2.2.0, December 2026. The app was largely rewritten for it, and so were these pages.

| You want to | Read |
|---|---|
| Set up, test and build | [development.md](development.md) |
| Understand how the app is built | [architecture.md](architecture.md) |
| Know what is still wrong | [known-issues.md](known-issues.md) |
| Get the app onto Google Play | [play-store-release.md](play-store-release.md) |

| Page | Contents |
|---|---|
| [features.md](features.md) | What each screen does |
| [architecture.md](architecture.md) | Entry points, folders, who owns which rule, navigation |
| [database.md](database.md) | Tables, several connections, migrations, backup files |
| [capture-and-ai.md](capture-and-ai.md) | Speaking, reading sentences, AI, waiting captures, sharing |
| [reminders-and-notifications.md](reminders-and-notifications.md) | Planning, ringing, Do Not Disturb, time zones |
| [android-native.md](android-native.md) | Kotlin code, permissions, channels |
| [design-system.md](design-system.md) | Colours, text, parts, words |
| [development.md](development.md) | Setup, checks, release build, testing on a phone |
| [code-standards.md](code-standards.md) | How code is written here |
| [known-issues.md](known-issues.md) | Limits and open problems |
| [play-store-release.md](play-store-release.md) | Requirements, forms, order of work |
| [decisions.md](decisions.md) | Why things are the way they are, and what is open |

## Keeping it correct

- Change the page in the same commit as the code.
- Describe what the code does, not what it should do.
- Do not write that something works on a phone before you have seen it there.
- Issue numbers such as K-147 are permanent. When one is fixed, remove it here and add a line to the [changelog](../CHANGELOG.md).
