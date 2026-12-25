# Capture and AI

How a spoken or typed sentence, or something shared from another app, becomes an item. Code: [features/capture](../lib/features/capture/), [features/share](../lib/features/share/).

## Ways in

| Entry | Opens |
|---|---|
| Microphone button on the four tabs | The capture sheet inside the app |
| Floating button, Quick Settings tile, long press on the app icon | The same sheet over the current app |
| Share in another app | [The share page](#share-to-aura) |

## The steps

```mermaid
flowchart TD
  W[Words, spoken or typed] --> Q{AI set up and<br/>agreed to?}
  Q -- no --> L[Read on the phone]
  Q -- yes --> N{Connection?}
  N -- "no, and a time was said" --> L
  N -- no --> Z["Waits on Home"]
  Z -- connected again --> A
  N -- yes --> A[AI service]
  A -- "no answer" --> L
  A --> S{Nothing guessed?}
  L --> S
  S -- yes --> V["Saved, with Undo"]
  S -- no --> R[The user checks it]
  R --> V
```

`CaptureController` in [capture_controller.dart](../lib/features/capture/presentation/capture_controller.dart) holds one sealed state:

| State | Meaning |
|---|---|
| `CapturePreparing` | The sheet has just opened |
| `CaptureReady` | The user can speak or type. Says why the last attempt ended here |
| `CaptureListening` | The microphone is on |
| `CaptureReading` | The words are being read |
| `CaptureReview` | The user has to look first |
| `CaptureSaved` | Saved. The app shows a message with Undo |
| `CaptureWaits` | No connection, and no time was said. The words are kept |

Every step raises a number. An answer that belongs to an older number is ignored, so that a late reply never overwrites something newer.

**Words are never lost.** If the sheet closes with something unsaved, it waits on Home. The same happens while the sheet is out of sight, in case Android ends the app.

## Consent

The first start explains that the voice goes to the phone's speech service and the words to the chosen AI service. If the user does not agree there, the first use of the microphone button explains it again. Only "Agree and start" or "Agree and speak" counts as a yes, and Android's request for the microphone comes right after it. Without it, the microphone stays off, none of the words are sent, and typed text is read on the phone.

The text and the answer are in [capture_consent.dart](../lib/features/capture/domain/capture_consent.dart). It has to say the same as the [privacy policy](../PRIVACY_POLICY.md). **If it ever covers more, use a new storage key,** so that everyone is asked again.

## Speech

AURA uses the speech service of the phone, through [SpeechChannel.kt](../android/app/src/main/kotlin/com/aura/aura/capture/SpeechChannel.kt). On most phones that is Google's, and it may use the internet. AURA stores no sound.

Each recording has a number, so that a late event of an earlier one can be told apart. The microphone stops when the user taps, falls silent, closes the sheet or leaves the app.

## Reading with AI

`AiClient` sends one request to any service with an OpenAI-style address: `POST <address>/chat/completions`, 25 seconds at most, without a retry.

| Sent | Not sent |
|---|---|
| The sentence, the names of the workspaces, date and time | Saved items, the user's name, other settings |

The sentence is marked as data. The answer is one JSON object, and `understandAnswer` checks **every field**, because a model can write anything. A field that cannot be read, a time in the past, an alarm without a time or `"sure": false` all mean that the user looks first.

| Problem | What happens |
|---|---|
| Wrong key, unknown model, no credit | Said plainly, with the way to the settings. Never hidden |
| Too slow, limit reached, service down | Read on the phone, with a notice |
| Unreadable answer | Read on the phone, with a notice |

### Providers

The list is in [ai_providers.dart](../lib/core/config/ai_providers.dart): Google Gemini, NVIDIA NIM, Groq, OpenRouter, the user's own computer, or any other address.

- **Each key belongs to one server.** Changing the service can never send a key to somebody else. See [secret_store.dart](../lib/core/security/secret_store.dart).
- **`http://` works only inside the user's own network.** Anywhere else, others could read the key.
- **When a service retires a model,** move its name to `retiredModels`. Phones that saved it then use the default instead. Check the list before each release.
- A new key is tested with a harmless question before it is saved.

## Reading on the phone

[local_parser.dart](../lib/features/capture/domain/local_parser.dart) understands simple English sentences. [spoken_time.dart](../lib/features/capture/domain/spoken_time.dart) finds dates, times, repetition and reminders in them.

The rules that keep it honest:

1. Only words that were really understood leave the sentence. The rest is the title.
2. If a word about time is left over, or something had to be guessed, the user looks before it is saved.
3. No time is invented. An alarm without a time asks for one, and so does a reminder for today that is said after 9:00, when reminders without a time come.
4. Dates count from the moment the user spoke, not from when the words are read.

What counts as a guess, and is asked about:

| Said | Why |
|---|---|
| "pay the bill at 9", in the evening | Tonight or tomorrow. "Tonight at 9" is clear |
| "every Monday, starting on the 5th" when that is a Tuesday | The day does not fit the rule |
| "on 3 March", more than about 11 months away | The year is probably a different one |
| "alarms for 6 and 7" | AURA sets one at a time |
| "make a note to call John at 5" | A note does not remind, so it becomes a task |

The tests are a table of sentences: [local_parser_test.dart](../test/features/capture/local_parser_test.dart). To fix a sentence, add it there first.

## Saving

`CaptureSaver` saves at once if nothing was guessed, and always offers Undo. These always ask first:

- deletions, with a list of what was meant,
- a workspace that does not exist yet,
- everything that waited for a connection and is over by now.

## Waiting captures

A reminder must not wait for a connection. If the words name a time and there is no connection, they are read on the phone and the user checks the result at once.

Other words go to `offline_queues` with the time at which they were said. They are read when the app is open and there is a connection. What could be saved is then named in one message, with Undo.

An engine claims a capture before it reads it, so that two cannot save the same one. The new item gets the ID of the capture, so that it is saved only once even if Android ends the app in between.

| It waits on Home as | Why | Next |
|---|---|---|
| `pending` | No connection, or the service was busy | Tried again by itself, five times |
| `review` | Something was guessed, or Undo was pressed | The user taps it and checks |
| `settings` | The AI refused, for example because of a wrong key | Tried again when the settings change, or the user sorts it |
| `failed` | Five attempts failed | The user taps it and sorts it |

## Share to AURA

[ShareActivity](../android/app/src/main/kotlin/com/aura/aura/share/ShareActivity.kt) copies what was shared, up to 10 files, and opens the share page. It suggests a note, which the user can change into a task or event.

| Shared | Result |
|---|---|
| Text | In the notes |
| A link and nothing else | The title of the page is looked up, always over `https`. Only the first 256 KB are read |
| Pictures | Attached. Their text is recognised on the phone and added to the notes. Latin letters only |
| Other files | Attached |

With AI set up and agreed to, "Fill in with AI" reads the text and fills in type, date and title. Nothing is sent before that tap.

If a file cannot be saved, nothing is, so that a second try does not create the item twice.
