# AURA

A planner for Android that listens. Tap a button, say what you need to remember, and AURA turns it into a task, an event, an alarm or a note.

Built with Flutter and Kotlin. No accounts, no server, no tracking. What you save stays on your phone.

> **Status:** version 2.2.0, not released yet. What is still missing for Google Play is in [the release guide](docs/play-store-release.md), and what does not work perfectly is in [known issues](docs/known-issues.md).

## What it does

- **Speak or type** from the app, a floating button over other apps, a Quick Settings tile or the app icon.
- **Reads dates, times and repetition** on the phone. With your own AI key it understands free speech in many languages: Google Gemini, Groq, OpenRouter, a model on your own computer, and others.
- **Saves at once when it is sure,** with Undo. It asks when it is not.
- **Reminders and alarms** that come when the app is closed and after a restart. Alarms ring until you stop them.
- **One day at a time,** with what is late, what waits and what is done.
- **Workspaces** for college, work and home.
- **Share to AURA** from any app. Text in pictures is recognised on the phone.
- **Backup** to a file, and import.

## Run it

You need Flutter 3.32.4, JDK 17 or 21, and the Android SDK.

```bash
flutter pub get
```

```bash
flutter run
```

An AI key is optional. Add it in the app under Settings, AI service. More is in [development](docs/development.md).

## Documentation

Start with the [index](docs/README.md), or go straight to:

- [Architecture](docs/architecture.md)
- [Development, tests and release build](docs/development.md)
- [Play Store release](docs/play-store-release.md)

## Privacy

If you agree, your voice goes to your phone's speech service, which may use the internet, and your words go to the AI service you chose. Nothing else leaves the phone, except a request for the title of a link you share and Google's own usage data for text recognition. See the [privacy policy](PRIVACY_POLICY.md).

## Licence

[MIT](LICENSE). Copyright 2026 Ishan Tare, [@ISHANTARE](https://github.com/ISHANTARE).
