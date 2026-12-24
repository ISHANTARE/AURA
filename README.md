# AURA

A voice-first personal assistant for Android. Tap the floating orb, say what you need to remember, and AURA turns it into a task, reminder, event, alarm or note.

Built with Flutter and Kotlin. There are no accounts, no server and no tracking. Your items are stored on your phone.

> **Status: in development, not ready for release.** Version 2.1.1 has known faults in its main features: the release build fails, scheduled reminders do not arrive, and AI capture does not work with the default settings. See [known issues](docs/known-issues.md).

## What it does

- **Voice capture** from a floating orb, over any app. You can also type.
- **AI understanding** through a provider you choose, using your own API key: Google Gemini, Groq, OpenRouter, NVIDIA or any compatible service. Without a key, a simple built-in parser is used.
- **Daily home screen** with an agenda, a day picker and overdue items.
- **Reminders and alarms**, a morning briefing and snooze.
- **Workspaces** that keep college, work and personal life apart.
- **Share to AURA** from other apps, with text recognition for images on the phone.
- **Offline queue** for things you say without a connection.

Some of these are incomplete. [Features](docs/features.md) says exactly what works today.

## Run it

You need Flutter 3.32.4, JDK 17 or 21, and the Android SDK.

```bash
flutter pub get
```

```bash
dart run build_runner build --delete-conflicting-outputs
```

```bash
flutter run
```

The second command is required, because a fresh copy does not compile without it. Then add your AI key in the app under Settings. Details and traps are in [development](docs/development.md).

## Documentation

Start with the [documentation index](docs/README.md). The most useful pages:

- [Known issues](docs/known-issues.md) and the order to fix them
- [Architecture](docs/architecture.md)
- [Play Store release](docs/play-store-release.md)

## Privacy

What you say is turned into text by your phone's speech service, which may use the internet. The text then goes to the AI provider you chose. The [privacy policy](PRIVACY_POLICY.md) has the details. It is still a draft.

## Licence

[MIT](LICENSE). Copyright 2026 Ishan Tare, [@ISHANTARE](https://github.com/ISHANTARE).
