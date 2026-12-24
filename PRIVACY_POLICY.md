# AURA Privacy Policy

> **Draft of 24 December 2026. Not ready to publish.** This note is for the project owner. Remove it before publishing.
>
> The text describes how version 2.1.1 handles data. Before it goes public:
>
> 1. **Fix K-03.** The microphone can currently start when the app is opened, so the first sentence of "Your voice" is not yet true.
> 2. **Fix K-58, K-59 and K-131.** The API key can be stored unencrypted, sent to the wrong provider, or sent over an unprotected connection.
> 3. **Add a contact email address** and an effective date.
> 4. **Decide** how long deleted items are kept (K-88) and what Google backup may contain (K-42), then update those sections.
> 5. Publish it as a web page and link it inside the app (K-08).
>
> The issues are described in [docs/known-issues.md](docs/known-issues.md).

**Effective date:** to be set

AURA is a personal assistant app for Android by Ishan Tare. This policy explains what happens to your data when you use it.

## In short

- Your tasks, reminders, notes and other items are stored on your phone.
- AURA has no accounts, no ads and no server of its own. The developer does not receive your data.
- What you say is turned into text by your phone's speech service, and the text is sent to the AI provider **you** choose.
- Some parts of the app come from Google and contact Google's servers.

## What is stored on your phone

- The items you create, and your workspaces.
- The text of what you said when you created an item by voice.
- Text, links and files you share to AURA, and text recognised in shared images.
- Your name, if you enter it, and your settings.
- Your AI provider's API key, normally in Android's encrypted storage. If that is not available on your phone, it is stored without encryption.

The database is protected by Android, which keeps other apps out. It is not separately encrypted.

**Backup.** If backup is switched on for your phone, Android may include AURA's data in your Google account backup.

## Your voice

AURA uses the microphone when you start a voice capture. The sound goes to the speech recognition service on your phone, which is usually Google's. **That service may send the recording over the internet** to turn it into text. Its provider's privacy policy applies.

AURA does not save sound recordings.

## AI processing

If you have added an API key, AURA sends the following from your phone directly to the provider you chose, such as Google Gemini, Groq, OpenRouter or NVIDIA:

- the text of what you said or typed,
- the names of your workspaces,
- the current date and time, and your time-zone offset.

It is used to work out what you want to save. The provider handles it under its own terms. **Some providers, including Google on its free tier, may use this text to improve their products, and people may read it.** Do not dictate anything you would not want them to see.

If you have not added a key, the text is processed on your phone. If you are offline, it is stored on your phone and processed when you are connected again.

## Sharing to AURA

- Text in images is recognised on your phone. The images are not uploaded.
- Shared files are copied into AURA's private storage.
- When you share a link, AURA opens that page to read its title and description. The website sees your internet address, as it does with a browser.

## Google components

- **Text recognition (ML Kit)** sends usage and diagnostic information to Google. It does not send your images or the recognised text.
- **Fonts** are downloaded from Google the first time they are needed, so Google sees your internet address.

## Permissions

| Permission | Why |
|---|---|
| Microphone | Voice capture |
| Display over other apps | The floating orb. Optional |
| Notifications | Reminders, alarms and briefings |
| Exact alarms | Reminders at the right minute |
| Run at startup, foreground service | Keeping the orb available |
| Internet | Your AI provider, shared links, fonts |
| Do Not Disturb access | Declared, but not used |

You can refuse or withdraw the microphone, overlay, notification and exact alarm permissions in Android's settings. You can type instead of speaking.

## Keeping and deleting data

- **Deleted items** disappear from the app, but stay in its database until you reset or uninstall the app.
- **Reset App Data** in Settings clears the database, your settings and your API key. Files you shared to AURA and earlier exports stay on the phone until you uninstall the app or clear its storage in Android's settings.
- **Uninstalling** removes everything AURA stored on the phone. Copies in a Google backup are managed in your Google account.
- **Text already sent to an AI provider** is outside AURA's control. Ask that provider to delete it.

You can export your items as a file in Settings. The export does not yet contain everything.

## Children

AURA is meant for people aged 18 and over.

## Changes

Changes to this policy will be published here with a new effective date.

## Contact

Ishan Tare, [github.com/ISHANTARE](https://github.com/ISHANTARE)

Email: to be added
