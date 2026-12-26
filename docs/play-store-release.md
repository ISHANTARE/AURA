# Play Store release

What Google Play requires, what AURA still needs, and in what order. Rules were checked on 24 December 2026 against Google's own pages, linked in [Sources](#sources). Google changes them often, so check again before you upload.

Items marked **unconfirmed** have no official source. Nothing here is legal advice.

## Where AURA stands

| Requirement | Status |
|---|---|
| Release bundle builds, targets Android 16 (API 36) | **Yes** |
| 64-bit, 16 KB memory pages, code shrinking | **Yes**, checked in a built bundle |
| Main features work | **Yes**, on a phone with Android 11. Android 14 and later are not tried yet, see [development.md](development.md#testing-on-a-phone) |
| Agreement before speech or text leaves the phone | **Yes** |
| Privacy policy that says what the app does, inside the app | **Yes** |
| Policy on a public page, with a contact email and a date | **No**, for the owner (K-08) |
| Upload key | **No**, for the owner. The build refuses to continue without one |
| Package name, app name, licence | **Not decided**, see [decisions.md](decisions.md#open-for-the-owner) |
| Declarations for the floating button and full-screen alarms | Texts are [below](#declarations), the video is missing |
| Reviewers can use the app without an AI key | **Yes**. Without a key, sentences are read on the phone |
| 12 testers for 14 days | Not started |
| Icon, feature graphic, screenshots, texts | Not started |

## Timeline

Plan for about **four weeks from the first test build** to being public, on top of the time to fix the app:

- Identity and phone verification of the developer account.
- 14 days in a row of closed testing with at least 12 testers.
- Up to about 7 days for Google to grant production access.
- Up to about 7 days for the normal app review, sometimes longer.

You can open the account and find testers while the fixes are being made. Aim for 15 to 20 people, because 12 must stay in for the full 14 days.

## Decide before the first upload

| Decision | Why now |
|---|---|
| **Package name** | It can never change after the first upload. `com.aura.aura` suggests ownership of aura.com, and another developer may already hold it (**unconfirmed**). Use one based on a domain or GitHub name you control |
| **App name** | Play already has many apps called Aura, including about a dozen AI assistants. Yours would be hard to find and could be reported as confusingly similar. A distinctive name or a longer title is safer. Search the Indian trade mark register first, classes 9 and 42 |
| **Countries** | Gemini's terms require the paid tier for users in the EEA, the UK and Switzerland. Starting with India and other countries outside those avoids that |
| **Trader status** | Every account must declare it. A free hobby app is unlikely to make you a trader. Selling or showing ads may, and traders' contact details are public |

## Order of work

1. Settle the decisions above, and revoke any key that was ever committed to this repository.
2. Open the developer account, verify identity and phone, and recruit testers.
3. Create the upload key and build the signed bundle.
4. Add an email and a date to the policy, and put it on a public page.
5. Test on real phones with Android 14 to 17, using the list in [development.md](development.md#testing-on-a-phone). Try every AI service with a real key.
6. Record the video of the floating button and take screenshots.
7. Fill in the Play Console forms, upload to closed testing, and wait out the 14 days.
8. Apply for production access.

## Requirements in detail

### Target API level

New apps have had to target API 36 since 31 August 2026. The last extension ended on 1 November. It needs Android Gradle Plugin 8.9.1 or later. The project has had both since December 2026.

Targeting 36 changes behaviour. The app draws behind the system bars, and orientation locks are ignored on screens 600 dp and wider. AURA handles both. The new back gesture is switched off on purpose, see [android-native.md](android-native.md#choices-that-look-odd-but-are-deliberate).

### Signing

Google holds the real signing key. You hold an upload key, which Google can reset if you lose it. Create it once, back it up outside the repository, and never commit it. Raise the build number for every upload.

If any key or token was ever committed to this repository, revoke it before release. Removing it from the current files does not remove it from the history.

### Developer account

- 18 or older, a one-time fee of US$25, government ID, and a real phone with Android 10 or later.
- Personal accounts created after 13 November 2023 must complete the closed test. Internal testing does not count towards it.
- Your legal name, country and developer email become public.

### Privacy

- The policy must be a public web page, linked in Play Console **and** inside the app. It must name a contact, the data types, who receives them, and how long they are kept.
- Before publishing [PRIVACY_POLICY.md](../PRIVACY_POLICY.md), add a contact email and a date. It is part of the app, so keep the web page and the file the same.
- Because speech goes to a third party, the app must explain this on a screen of its own, right before the microphone request, and get a clear yes. The policy alone is not enough, and closing the screen is not consent.
- Since 15 July 2026 the policy expressly covers data sent to AI services.

The app does this at the first start and, if that was skipped, before the first capture. See [consent](capture-and-ai.md#consent).

### Data safety form

These are suggestions. The declaration is yours.

| Data | Suggested answer |
|---|---|
| Spoken and typed text sent to the AI service | Collected, for app functionality, optional, encrypted in transit |
| Voice recordings | Collected, to be cautious, because the phone's speech service may send audio away. Google gives no explicit answer for this case (**unconfirmed**) |
| Device IDs and diagnostics | Collected, for analytics, because of ML Kit's own usage metrics |
| Tasks, notes, text read from pictures | Not declared while they stay on the phone |

"Encrypted in transit" is right: AURA refuses a plain `http://` address for an AI service outside the user's own network, and it reads the title of a shared page over `https://` only. That request sends nothing but the address of the page.

### Declarations

**Floating button** (foreground service, type `specialUse`). Play Console asks what it does, what the user loses without it, and for a video.

> The user can switch on a floating button in the settings. It stays over other apps, so that a task or reminder can be spoken the moment it comes to mind. The service only keeps the button visible. It does not record: the microphone is used only after a tap, while the capture sheet is on the screen. It is off by default and can be turned off in the settings or in its notification. If Android stops it, the button disappears and the user has to open the app first.

The video should show: switching it on, allowing "Display over other apps", the button over another app, a capture, and turning it off. Mention the button in the store description as well.

**Ringing alarms** (foreground service, type `systemExempted`). Android allows this type to apps with the exact alarm permission. If the form offers it:

> Rings and vibrates for an alarm that the user has set, for at most 10 minutes, until they press Stop or Snooze.

**Full-screen alerts** (`USE_FULL_SCREEN_INTENT`). Google grants it by itself only to alarm and calling apps. Setting alarms is one of AURA's four main tabs, so declare it as an alarm function. If Google does not agree, alarms still ring and show a notification, and the user can allow the full screen in the phone's settings.

**Exact alarms.** `SCHEDULE_EXACT_ALARM` needs no declaration. The user allows it, and AURA works without it, only later. `USE_EXACT_ALARM` is for apps whose main purpose is an alarm, a timer or a calendar.

On Android 17, sound from the background can be silenced. Test alarms with the app closed.

### Other forms

| Form | Answer |
|---|---|
| Target audience | 18 and over only. Gemini's terms require it |
| Ads | None |
| Financial features | None. Every app has to fill this in, before a closed test already |
| Health apps | None. The same applies |
| Content rating | Fill in the questionnaire |
| Account deletion | Not applicable, there are no accounts |
| Access for reviewers | No login. Say that an AI key is optional, and give a sentence to try, such as "Call the dentist tomorrow at 5 pm" |
| AI-generated content | Probably exempt, because the AI only structures the user's own words. It would apply if you add chat |

Play Console lists every form under "App content". Work through all of them, because the list changes.

### Store listing

| Item | Requirement |
|---|---|
| Title, short text, full text | 30, 80 and 4,000 characters |
| Icon | 512 × 512 PNG |
| Feature graphic | 1024 × 500, no transparency |
| Phone screenshots | 2 to 8. Four or more at 1080 px to be recommended by Play |

No emoji, no ranking or price claims, and no other company's brand in the title, so no "Gemini". Take new screenshots, because the ones in the repository show an old interface. Claim only what works.

## AI services

Checked on 24 December 2026.

| Model | Status |
|---|---|
| `gemini-3.5-flash-lite` | Active, free tier, no end date announced. **The app's default** |
| `gemini-3.8-flash` | Active, free tier, no end date announced. Offered in the app |
| `gemini-2.0-flash`, `gemini-1.5-flash`, `gemini-1.5-pro` | Shut down. The app replaces them with its default |
| `gemini-3.6-flash` | Active, free tier. Google's named replacement for 2.0 Flash |
| `gemini-3.1-flash-lite` | Ends 7 May 2027. Avoid |
| `openai/gpt-oss-120b`, `openai/gpt-oss-20b` on Groq | Active. Offered in the app |
| `llama-3.3-70b-versatile` on Groq | Enterprise customers only |

Models are retired about once a year. Until the app loads the list from the provider, check [ai_providers.dart](../lib/core/config/ai_providers.dart) before every release.

Try every preset with a real key before release. The rules for creating Gemini keys changed in May 2026, so check that the help text in the app still matches.

**NVIDIA's hosted service is a trial.** It records what is sent and asks users not to send personal or confidential data, which is what AURA sends. The app warns about this next to the preset. Consider removing it (K-147).

Under Gemini's terms:

- Users must be 18 or older.
- On the free tier, Google may use the text to improve its products, and people may read it. Tell users before they dictate private notes.
- The terms describe the service as for developers. Whether they allow an app in which each user brings their own key is unclear (**unconfirmed**).

## Toolchain and packages

The project uses Flutter 3.32.4 from June 2025. The latest stable version is 3.50.4.

| Route | What it takes | Verdict |
|---|---|---|
| A. Stay on 3.32 | Nothing more. API 36 is set by hand | Where the project is now |
| **B. Flutter 3.35 to 3.41** | API 36 is the default from 3.35.7 | **Suggested after the first release** |
| C. Flutter 3.50 | Android Gradle Plugin 9.1.1, Gradle 9.3.1, Kotlin 2.4.10 | Best later, as its own project |

| Package | Now | Latest | Note |
|---|---|---|---|
| `sqlite3_flutter_libs` | 0.5.42 | End of life | Use `sqlite3` 3.x |
| `flutter_secure_storage` | 9.2.4 | 11.2.0 | Check that saved keys survive |
| `flutter_riverpod` | 2.6.1 | 3.5.0 | |
| `go_router` | 14.8.1 | 18.2.1 | |
| `drift` | 2.31.0 | 2.36.0 | |
| `permission_handler` | 11.4.0 | 13.1.1 | |
| `connectivity_plus` | 6.1.5 | 7.3.2 | |
| `google_mlkit_text_recognition` | 0.13.1 | 1.0.3 | |

Upgrade Flutter first, because many latest versions need 3.44. Change one package at a time, so that you know which change broke what. None of this is needed for the first release.

## After release

- Watch **Android vitals** in Play Console: crashes under 1.09%, freezes under 0.47%. It needs no extra SDK, so the "no tracking" promise stays true. Adding a crash-reporting service would change both the policy and the data safety form.
- From 15 February 2027, Google checks memory use and code shrinking.
- From 1 February 2027, updates without 16 KB page support are refused. AURA already passes.
- The date for API 37 is not announced. In past years it was 31 August (**unconfirmed**).

## Still unconfirmed

1. Whether `com.aura.aura` is free.
2. The trade mark status of "Aura" in India.
3. How to declare the phone's speech service in the data safety form.
4. Whether Gemini's terms allow an app where users bring their own key.
5. When Google's developer verification reaches India. It affects APKs shared outside Play.
6. When India's data protection rules start to apply. Law firms say about May 2027.
7. Whether the overlay permission needs its own declaration. None was found.

## Sources

Play Console Help pages are at `https://support.google.com/googleplay/android-developer/answer/<number>`.

| Topic | Source |
|---|---|
| Target API level | Help 11926878, [Android](https://developer.android.com/google/play/requirements/target-sdk), [Android 16 changes](https://developer.android.com/about/versions/16/behavior-changes-16) |
| Testing with 12 testers | Help 14151465 |
| Account, identity, public details | Help 6112435, 10841920, 13628312, 17594752 |
| Developer verification | [Android](https://developer.android.com/developer-verification/guides) |
| Signing and bundles | Help 9842756, 9859372 |
| Foreground services | Help 13392821, 16559646 |
| Exact alarms, full-screen alerts | Help 16558241, [Android](https://developer.android.com/about/versions/14/changes/schedule-exact-alarms) |
| Background sound on Android 17 | [Android](https://developer.android.com/about/versions/17/changes/bg-audio) |
| User data, AI services | Help 10144311, 17134731 |
| Data safety form | Help 10787469, [ML Kit disclosure](https://developers.google.com/ml-kit/android-data-disclosure) |
| Speech recognition | [Android](https://developer.android.com/reference/android/speech/SpeechRecognizer) |
| Review access | Help 10788890 |
| AI-generated content | Help 13985936 |
| Store listing | Help 9866151, 9859152, 9898842, 9888374 |
| 16 KB pages | [Android](https://developer.android.com/guide/practices/page-sizes) |
| Vitals, memory rules | [Android](https://developer.android.com/google/play/vitals), Help 18852573 |
| Gemini models and terms | [Deprecations](https://ai.google.dev/gemini-api/docs/deprecations), [Terms](https://ai.google.dev/gemini-api/terms) |
| Groq models | [Deprecations](https://console.groq.com/docs/deprecations) |
| Flutter and Android tools | [Flutter](https://docs.flutter.dev/release/breaking-changes/android-build-tool-minimum-versions) |
| Package versions | pub.dev |
