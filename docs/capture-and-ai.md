# Capture and AI

How a spoken sentence, typed text or shared file becomes an item. Code: [lib/features/capture/](../lib/features/capture/).

> **Not working today.** With default settings every AI capture fails: the default URL returns 404 (K-04) and the default models no longer exist (K-05). The microphone can also start when the app is merely opened (K-03).

## Ways in

| Entry | What opens |
|---|---|
| Tap the floating orb | `AuraCaptureActivity`, over the current app |
| Quick Settings tile | The same activity. Crashes on Android 14 and later (K-40) |
| Launcher icon long press, "Voice capture" | The same activity |
| Orb card on Home, or the button in an empty agenda | A bottom sheet inside the main app |
| Android share sheet | The separate [share flow](#share-to-aura) |

## The pipeline

```mermaid
flowchart TD
  S[Speech or typed text] --> N{Network?}
  N -- no --> Q[(Offline queue)]
  Q -- back online --> P
  N -- yes --> K{API key set?}
  K -- no --> L[Local parser]
  K -- yes --> A[AI provider]
  A -- "bad key or bad model" --> E[Error shown]
  A -- "timeout, 429, 5xx, bad reply" --> L
  A --> C{"Confidence at least 0.90 and<br/>alarm, task, reminder or note?"}
  C -- yes --> W[Saved without asking]
  C -- no --> R[Confirmation card]
  L --> R
  R -- confirm --> W2[Saved]
  P[Queue processor] --> W3["Saved, then a notification"]
```

### 1. Listening

`CaptureNotifier` in [capture_provider.dart](../lib/features/capture/presentation/providers/capture_provider.dart) is the state machine.

| State | Meaning |
|---|---|
| `idle` | Nothing happening |
| `starting` | Recogniser starting |
| `listening` | Partial text arriving. A 2.5 second silence timer restarts with each new word |
| `textInput` | The user chose to type |
| `processing` | Waiting for the AI or the local parser |
| `confirming` | A confirmation card is shown |
| `savedSuccess` | Saved. Closes itself after 1.4 seconds |
| `error` | A message, with retry or type options |
| `autoStopped` | Defined but never used |

Speech recognition uses Android's default `SpeechRecognizer`. That service belongs to the phone, usually Google's, and **may send audio over the network**. The code does not ask for on-device recognition.

The language is the `VOICE_LOCALE` setting, or the phone's language if none is set.

Only partial text and audio level reach the app. Final results, state changes and errors are sent on channels the Dart side never listens to (K-24).

### 2. Understanding

`LlmApiDataSource` in [llm_api_datasource.dart](../lib/features/capture/data/datasources/llm_api_datasource.dart) calls any service that offers an OpenAI-style chat endpoint.

| Property | Value |
|---|---|
| Request | `POST <base URL>/chat/completions`, key in the `Authorization` header |
| Parameters | `temperature` 0.1, `max_tokens` 1000, JSON reply |
| Timeout | 30 seconds, no retry |
| Rate limit | 12 requests in any 60 seconds, per instance. Gemini's free tier allowed 15 when this was chosen |

**What is sent:** the transcript, the names of all workspaces, the current local time and weekday, and the time-zone offset.

**Which settings win:** the user's setting, then `--dart-define`, then the default in `app_config.dart`. A `.env` layer exists in the code but never applies (K-86).

| Preset | Base URL | Default model | Status on 24 December 2026 |
|---|---|---|---|
| Google Gemini | `…googleapis.com/v1beta/openai/` | `gemini-2.0-flash` | URL gives 404, model shut down 1 June 2026 |
| Groq | `api.groq.com/openai/v1` | `llama-3.3-70b-versatile` | Shut down 16 August 2026 |
| OpenRouter | `openrouter.ai/api/v1` | `google/gemini-2.0-flash-001` | Not in the public model list |
| NVIDIA NIM | `integrate.api.nvidia.com/v1` | `meta/llama-3.3-70b-instruct` | Not in the public model list |
| Local LLM | `http://10.0.2.2:11434/v1` | `llama3.2` | Address exists only in the Android emulator |
| Custom | Typed by the user | Typed by the user | Depends on the values |

**What the reply leads to:**

| Reply | Result |
|---|---|
| No key set | Local parser, with a notice |
| 401 or 403 | Error: invalid key |
| 400 or 404 | Error: model not found. Gemini also answers 400 for a wrong key, so this message can mislead (K-57) |
| 429, other errors, timeout, unreadable JSON | Local parser, with a notice |

Configuration errors are shown on purpose. An earlier version fell back silently and hid broken setups.

### Intents

| Intent | Creates |
|---|---|
| `create_task`, `create_reminder` | An item of kind `task` |
| `create_event` | An item of kind `event` with start, end and place |
| `create_alarm` | An item of kind `alarm`. With no time given, 30 minutes from now |
| `add_note` | An item of kind `note` |
| `create_workspace` | A workspace |
| `delete_task` | Deletes the one item that matches |
| `delete_workspace` | Deletes the workspace **and every item in it** |
| Anything else | A task |

### The local parser

[local_intent_parser.dart](../lib/features/capture/domain/services/local_intent_parser.dart) uses regular expressions. It handles every capture for users without an API key, and every failed AI call.

It knows "tomorrow" and "at H[:MM] [am|pm]", and nothing else about dates. When it finds no time it picks 9 AM instead of leaving the date empty. As a result it often sets wrong times (K-33).

### 3. Choosing a workspace

[workspace_router_usecase.dart](../lib/features/capture/domain/usecases/workspace_router_usecase.dart), first match wins:

1. Exact name, ignoring case.
2. One name contains the other.
3. A shared word of three or more letters.
4. Same broad category (work, personal, health, finance, learning).
5. Otherwise, suggest a new workspace with the spoken name.

If there is no hint, the item goes to the first workspace in the database, or to a new one called "General".

### 4. Confirming and saving

The card depends on the intent: a general card for tasks, reminders and events, plus separate cards for alarms, notes, workspaces and deletions.

**Auto-save skips the card** when the model reports a confidence of 0.90 or more, the intent is an alarm, task, reminder or note, and the local parser was not used. There is no undo. This breaks the project's own rule that AI never acts silently, recorded as [ADR-004](decisions.md#architecture-decisions). The owner should decide which one stands.

Saving goes through `ExecuteAiActionUseCase` and `CreateTaskUseCase`. The item is inserted in a transaction and its reminders are scheduled afterwards, so a scheduling failure cannot lose the item. The alarm card is an exception: it saves through the alarm editor.

## Offline queue

When the phone is offline the transcript goes into `offline_queues`. The processor runs at startup and on every connectivity change.

- Items are processed oldest first and saved without confirmation, always into the first workspace. A notification follows.
- Deletions are never executed. The user gets a notification, but the request is then dropped (K-54).
- After five failures a row is marked failed. "TAP RETRY" on Home does not work (K-30).
- "Tomorrow" is worked out when the queue runs, not when the user spoke (K-29).

## Share to AURA

Accepts text, images, audio, video and PDF. **No AI is used in this flow.**

| Shared | What happens |
|---|---|
| Image | Text recognition on the phone (Latin script). Text goes in the notes, image attached |
| Text | Goes in the notes |
| A link on its own | The page is fetched. Title and a description go in the notes |
| Text that contains a link | Treated as text. The link is not fetched |
| PDF, audio, video | Attached only. The content is not read |
| Several files | Only the first is used. The others are lost without a message (K-56) |

Saving always creates a task with no date, in the first workspace.

## API key storage

[secret_store.dart](../lib/core/security/secret_store.dart) keeps one key in encrypted storage. If encrypted storage fails, it writes the key to plain preferences without telling the user (K-58). There is one slot for all providers, so changing the preset sends the old key to the new provider (K-59).

## Tests

Covered: error mapping, rate limiter, use cases, queue, workspace router, local parser.
Not covered: the state machine, the speech bridge, the share flow, link reading, text recognition, key storage, and every card.
