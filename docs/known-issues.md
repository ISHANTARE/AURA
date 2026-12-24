# Known issues

All problems found in the full review of 24 December 2026, at commit `5cae9f7` (branch `Ver3`, version 2.1.1+3). File and line references are for that commit. No code was changed during the review.

**How sure are these?** Most were found by reading the code and tracing it through the plugins and Flutter itself. Those marked **Run** were also reproduced by building, testing or calling the real service. Those marked **Device** still need a check on a phone. Nothing in this review was run on a phone.

**Severity**

| Level | Meaning | Count |
|---|---|---|
| P0 | Blocks a release, or breaks the product or its privacy promise for everyone | 8 |
| P1 | A main feature is broken, or data is wrong or lost in normal use | 35 |
| P2 | Wrong in some situations, or a serious gap in quality | 75 |
| P3 | Minor | 16 |

Short file names mean these files: `notification_service.dart` is the one in `lib/features/reminders/data/services/`, `AndroidManifest.xml` is the one in `android/app/src/main/`, and Kotlin files are in `android/app/src/main/kotlin/com/aura/aura/`.

IDs are permanent. When an issue is fixed, move it to the changelog and do not reuse the number.

## Order of work

Fix in this order. Later steps depend on earlier ones, and some faults only show once others are gone.

| Step | Goal | Issues |
|---|---|---|
| 1. Make it build | Anyone can clone, test and build. CI runs on the working branch | K-01, K-09, K-140, K-143 |
| 2. Stop the privacy faults | No hidden recording, no false statements | K-03, K-08, K-42, K-58 |
| 3. Make reminders arrive | Fix delivery, then everything it has been hiding | K-02, then K-10 to K-23 and K-60 |
| 4. Make capture work | URL, models, speech bridge, honest results | K-04, K-05, K-24 to K-36 |
| 5. Fix daily use | First run, Home, editing, deleting | K-37 to K-41, K-106, K-108, K-109 |
| 6. Prepare the release | Android 16 target, signing, store requirements | K-06, K-07, [play-store-release.md](play-store-release.md) |
| 7. Clean up | Dead code, structure, look, accessibility | The rest, and [code-standards.md](code-standards.md) |

Do K-06 early if a Flutter upgrade is part of it, so that later work is tested on the final version.

---

## P0: release blockers

### K-01 The release build fails
- **Where:** `android/app/src/main/res/xml/network_security_config.xml:3` and `:14`
- **What:** Two comments contain a dash saved in the wrong encoding, so the file is not valid XML. It came in with commit `22d3fd0` on 17 November.
- **Effect:** No APK or app bundle can be built from the current code.
- **Fix:** Save the file as UTF-8. Build Android in CI.
- **Evidence:** Run. The build fails, and succeeds once only this file is re-encoded.

### K-02 Scheduled reminders, alarms, snoozes and briefings never arrive
- **Where:** `android/app/src/main/AndroidManifest.xml:109-118`
- **What:** `flutter_local_notifications` needs the app to declare three receivers: `ScheduledNotificationReceiver`, `ScheduledNotificationBootReceiver` and `ActionBroadcastReceiver`. The August rebuild (commit `8c5e95d`) removed them.
- **Effect:** The app says "Reminder set" and nothing happens at that time. The buttons on notifications do nothing, and nothing is restored after a restart. Notifications shown while the app is open still work, which hides the fault.
- **Fix:** Declare the receivers as the plugin's README shows. Add a test on the merged manifest.
- **Evidence:** The built release manifest contains none of them. Device: set a reminder two minutes ahead to see it.

### K-03 The microphone can start whenever the app is opened
- **Where:** `MainActivity.kt:36-48`, `floating_capture_overlay_screen.dart:42-44`, `capture_provider.dart:262-280`
- **What:** On launch the app prepares a hidden capture engine. The capture screen inside it starts listening as soon as it is built, whether or not anyone can see it.
- **Effect:** With microphone permission granted, AURA listens after a cold start with nothing on screen. What it hears can be sent to the AI provider and saved as an item.
- **Fix:** Start listening only when the capture activity is actually visible.
- **Evidence:** Run for the Dart half: in a test with a zero-size window and no input, this screen calls `startListening`. The Kotlin half was traced. Device: open the app and watch for the microphone indicator. Do this first.

### K-04 AI capture fails with the default Gemini address
- **Where:** `app_config.dart:13`, `settings_screen.dart:79,771`, `llm_api_datasource.dart:219`
- **What:** The address ends in `/` and the code adds `/chat/completions`, which makes a double slash.
- **Effect:** Every request returns 404, and the user is told the model does not exist.
- **Fix:** Normalise the address where the request is built. Changing only the default is not enough, because Settings has already saved the bad address for existing users.
- **Evidence:** Run. With a dummy key, the double slash gives 404 and a single slash gives "Please pass a valid API key".

### K-05 The default AI models no longer exist
- **Where:** `app_config.dart:18`, `settings_screen.dart:140-159,772-781`
- **What:** Gemini 2.0 Flash was shut down on 1 June 2026 and Groq's default on 16 August 2026. The OpenRouter and NVIDIA defaults are not in those providers' public lists.
- **Effect:** No cloud preset works, even with K-04 fixed.
- **Fix:** Choose current models, replace retired names already saved on phones, and load the list from the provider instead of fixing it in the code. Add a "Test connection" button. See [play-store-release.md](play-store-release.md#ai-providers).
- **Evidence:** Provider deprecation pages and public model lists.

### K-06 The app targets Android 15, and Google Play requires Android 16
- **Where:** `android/app/build.gradle.kts:39`
- **What:** The target is API 35. New apps have needed API 36 since 31 August 2026.
- **Effect:** Google Play rejects the upload.
- **Fix:** Target 36, which needs Android Gradle Plugin 8.9.1 or later. Then recheck edge-to-edge layout, the back gesture and tablets.

### K-07 A release build without a key is signed with the debug key
- **Where:** `android/app/build.gradle.kts:56-63`
- **What:** If `key.properties` is missing, the build falls back to the debug key and reports success. The file is missing on this machine.
- **Effect:** Google Play rejects the bundle. Users who install such a build directly cannot update it to the real one later.
- **Fix:** Create an upload key, back it up, and make the release build fail without it.
- **Evidence:** Run. The bundle built in this review carries the Android Debug certificate.

### K-08 Privacy statements are untrue, and the app has no privacy policy link
- **Where:** `permission_rationale_service.dart:19-20`, `settings_screen.dart`, `AuraSpeechChannel.kt:95-108`
- **What:** The microphone dialog says audio is "transcribed on-device and never saved or transmitted externally". The code uses the phone's default speech service, which may send audio to its provider. The text is then sent to the AI provider and stored. Nothing in the app links to a policy or asks for consent before sending speech to a third party.
- **Effect:** Breaks Google Play's user data policy and the user's trust.
- **Fix:** Correct the dialog, add a consent step before the first capture, host the policy, and link it from onboarding and Settings. [PRIVACY_POLICY.md](../PRIVACY_POLICY.md) now describes what the code really does.

---

## P1: broken main features

### Project setup

**K-09 A fresh clone does not compile, and CI has never run.** Two generated files are ignored by git (`.gitignore:31`) while five are committed. CI covers only `main` and `master`, and has no code generation step. `.fvmrc` names a Flutter version that cannot build the project. *Fix:* treat all generated files the same way, run CI on the working branch, and fix one Flutter version everywhere. *Evidence:* Run.

### Reminders and alarms

Most of these are hidden by K-02 and will appear once it is fixed.

**K-10 An alarm is one short beep.** It does not keep ringing, wake the screen, or offer Stop and Snooze. The code asks for a full-screen alert without declaring the permission for it. `notification_service.dart:142-152,295-383`. *Fix:* first decide whether AURA is an alarm clock. If so, build a ringing screen. If not, rename the feature.

**K-11 MARK DONE and SNOOZE do nothing.** The item ID is missing from the saved action, so the app throws the action away. The running app also reads a stale copy of the list. `notification_service.dart:23,26`, `app.dart:131-161`. *Fix:* restore the ID, reload preferences, and test the round trip.

**K-12 Tapping a reminder with the app closed opens Home.** `getNotificationAppLaunchDetails` is never called. *Fix:* read it once at startup and pass it to the existing tap handler.

**K-13 A system settings page opens on every cold start.** On Android 14 and later this repeats until exact alarms are allowed, and it appears before onboarding has explained anything. `main.dart:35-41`, `notification_service.dart:162-183`. *Fix:* ask during onboarding, or when the user first sets an alarm.

**K-14 The morning briefing is unreliable.** Without exact-alarm permission it is never scheduled, because an error is swallowed. Otherwise its text is usually a day old, it can come at 9 AM instead of the chosen hour, and it stops after a day without opening the app. A new hour takes effect only at the next daily scheduling. `briefing_scheduler.dart:52-129`. *Fix:* write the text when it is shown, allow inexact timing, and reschedule when the hour changes.

**K-15 Repeating reminders stop.** After one fires, the next is calculated but not scheduled until the app has been opened again. Someone who does not open the app gets one reminder. `reminder_scheduling_service.dart:452-478`. *Fix:* schedule in the same step, and use repeating Android schedules where possible.

**K-16 "Every week" means every day.** Unknown rules, including the AI's `weekly`, are treated as daily. `recurrence_resolver.dart:91-101`. *Fix:* ask the model for weekdays, convert them to one rule format, and reject anything unknown.

**K-17 Voice alarms repeat when they should not, or do not when they should.** "Alarm for 7 tomorrow" opens an editor set to all seven days and drops the date. "Every day at 7", saved automatically, rings once. `edit_alarm_modal.dart:113-116`, `execute_ai_action_usecase.dart:39-64`. *Fix:* pass the date and the repetition through both paths, and default to once.

**K-18 Alarms and repeating items stay overdue for ever.** Their stored date never moves, and overdue checks do not leave alarms out. `overdue_reminder_usecase.dart:31-35`, `home_providers.dart:76-82,104-108`. *Fix:* leave alarms out, and use the next occurrence for repeating items.

**K-19 The triage sheet damages alarms.** "Today" and "+1 Day" can ring an old alarm at once and remove its weekly schedule. "Done" cancels the whole series. Because of K-18, alarms are exactly what this sheet shows. `overdue_triage_sheet.dart:226-281`.

**K-20 Snooze overwrites the whole schedule.** Every reminder of the item moves to the snooze time, so several arrive together and lead times are lost. Snoozing one day of a weekly alarm cancels the other days. `reminder_scheduling_service.dart:163-218`. *Fix:* treat a snooze as one extra reminder and leave the rest alone.

**K-21 Finished and deleted items still remind.** Completing from the detail screen or a notification, completing or deleting a subtask, and deleting a workspace all skip the cancel step. The resync does not repair it. `task_detail_screen.dart:167-187`, `workspace_dao.dart:112-128`, `app.dart:163-164`. *Fix:* one service for complete, reopen, delete and reschedule, used by every screen.

**K-22 Changing a deadline does not move the reminder.** A task that had no deadline never gets one. `task_detail_screen.dart:442-476`. *Fix:* as K-21.

**K-23 Sound settings do nothing.** Since Android 8 the sound belongs to the notification channel, and both channels are created with the default. `notification_service.dart:124-153`. *Fix:* for alarms, play the sound from the ringing screen. For reminders, link to the system's channel settings.

### Capture

**K-24 Speech errors never reach the screen.** Kotlin and Dart use different channels for errors, state and final text. With silence, no network or no permission, the sheet shows "Listening" for ever. Capture never asks for the microphone itself. `AuraSpeechChannel.kt:65-77,124-155`, `speech_channel.dart:39-61`. *Fix:* one typed event stream, and a permission check before starting.

**K-25 STOP & PROCESS can lose the last words.** The text is copied before the final result arrives. `capture_provider.dart:190-209`.

**K-26 "Open AI Settings" breaks the orb.** From the orb, it moves the hidden capture engine to Settings, and every later orb tap shows Settings until the app is killed. `voice_capture_overlay.dart:499-502`. *Fix:* open Settings in the main app.

**K-27 Cancelling does not stop a capture.** A request already running still finishes and can save an item. Dismissing the in-app sheet leaves the microphone on. `capture_provider.dart:252-280,385-390`. *Fix:* give each capture an ID and ignore late results. Cancel when the sheet closes.

**K-28 A double tap saves twice.** `capture_provider.dart:188-220,316-320`. *Fix:* change the state before the first wait, and ignore repeat calls.

**K-29 Offline "tomorrow" lands on the wrong day.** The date is worked out when the queue runs, not when the user spoke. `offline_queue_processor.dart:90-92`. *Fix:* pass the capture time to the parser.

**K-30 Failed offline captures cannot be retried.** "TAP RETRY" leaves the attempt count at its limit, so the item fails again at once. Having no workspace also uses up attempts. The text cannot be seen anywhere. `offline_queue_dao.dart:96-99`, `offline_queue_processor.dart:76-86`.

**K-31 The result is always "Task Created Successfully".** Also after a deletion, and when nothing was found to delete. `voice_capture_overlay.dart:170-181`. *Fix:* show what was saved and when, with Undo.

**K-32 Deleting by voice does not show what will go.** The card shows only the spoken words. "Delete task milk" can delete "Weekly groceries" because its notes mention milk. Deleting a workspace also deletes every item in it, without saying so and with no way to restore. `delete_confirmation_card.dart`, `execute_ai_action_usecase.dart:84-148`. *Fix:* find the match first, then show its real title and the number of items.

**K-33 Without an API key, times are often wrong.** "Remind me to call mom at 5" becomes 5 AM. "Wake me up at 7 am" becomes one hour from now. "Buy milk" gets a 9 AM deadline. Every new user starts in this mode. `local_intent_parser.dart`. *Fix:* leave the date empty when none was given, and support the common phrases, or present this mode as limited.

**K-34 A settings error loses what was said.** The error screen does not show the text or save it, and "Type Manually" opens an empty box. `capture_provider.dart:281-293`, `voice_capture_overlay.dart:425-524`.

**K-35 Event times are not shown before saving.** The card says "No deadline" for an event with a start time, and a date set there does not change when the reminder fires. `confirmation_box.dart:113-178`.

**K-36 Items saved from the orb or share sheet do not appear in the open app.** Each engine has its own database connection and does not see the others' changes. `providers.dart:24-98`. *Fix:* refresh on resume. Later, share one connection. *Evidence:* Device.

### Home, onboarding, items

**K-37 Home stays on yesterday after midnight** if the app stays in memory, which the orb makes likely. The counts change and the list does not. `home_providers.dart:13-16`.

**K-38 Onboarding cannot be finished as designed.** Slide 3 has no Continue button, slide 5 is reachable only by swiping, and "Tap orb to speak" does nothing. `onboarding_screen.dart:87-106,349-401,518-537`.

**K-39 Deleting from the item menu looks as if it failed.** The item is deleted, but the screen stays open on it and its reminder is not cancelled, because the menu's own context is already gone. An empty `catch` hides the error. `task_options_sheet.dart:145-149,233-243`.

### Android

**K-40 The Quick Settings tile crashes on Android 14 and later.** `AuraTileService.kt:13` uses a call that newer Android rejects. *Fix:* use the `PendingIntent` version. *Evidence:* platform documentation, Device.

**K-41 A hidden orb comes back.** The user's choice is not stored. Every launch, and every accent change, starts it again. `app.dart:61`, `AuraChannelRegistrar.kt:113-124`.

**K-42 User data is included in Google backup by default.** The app never decides whether it should be. After a restore, the API key cannot be decrypted. `AndroidManifest.xml:14-20`. *Fix:* choose what to back up, and always exclude the key.

**K-43 Sharing a large file can freeze the app.** Files are copied on the main thread, with no size limit. `AuraShareActivity.kt:57-62,201-236`.

---

## P2 and P3

### Capture and AI

| ID | Level | Problem | Where |
|---|---|---|---|
| K-50 | P2 | Auto-save trusts a confidence figure the model makes up. It can also create a workspace, and there is no undo | `capture_provider.dart:262-280,327-332` |
| K-51 | P2 | The share screen runs the whole app startup: queue, nudges, briefing, resync, permission request | `app.dart:46-65` |
| K-52 | P2 | Two engines can process the same offline capture and create it twice | `offline_queue_processor.dart:62-123` |
| K-53 | P2 | Offline captures are saved without review, always in the first workspace, ignoring the one the user named | `offline_queue_processor.dart:70-112` |
| K-54 | P2 | Offline deletions announce "requires your confirmation" and are then dropped | `offline_queue_processor.dart:96-105` |
| K-55 | P2 | A short server error makes the queue save a poor local guess for good. Without an API key, captures wait for a network they do not need | `offline_queue_processor.dart:90`, `llm_api_datasource.dart:262-302` |
| K-56 | P2 | Sharing promises more than it does: several files become one, text files arrive empty, PDF, audio and video are not read, and an old share can reappear | `AuraShareActivity.kt:80-133`, `process_shared_content_usecase.dart:60-71` |
| K-57 | P2 | A wrong Gemini key is reported as a missing model | `llm_api_datasource.dart:254-260` |
| K-58 | P2 | If secure storage fails, the API key is saved unencrypted, without telling the user | `secret_store.dart:45-50` |
| K-59 | P2 | Changing provider sends the old key to the new one. Clearing the key field does not delete the key until SAVE ALL SETTINGS | `settings_screen.dart:130-138,766-788` |
| K-76 | P2 | A time with a UTC offset is shown and saved at the wrong hour | `intent_result.dart:83-90` |
| K-77 | P2 | Link previews often take the wrong description, and downloads have no size limit | `link_reader_data_source.dart:21-56` |
| K-78 | P2 | A slow AI request can hold the screen for about 90 seconds and cannot be stopped | `llm_api_datasource.dart:27-44,233-244` |
| K-79 | P2 | Leaving the capture sheet with Home or Back does not stop listening | `AuraCaptureActivity.kt` |
| K-112 | P2 | The Local LLM preset cannot work on a phone: the address exists only in the emulator, and an empty key switches to the local parser | `settings_screen.dart:782-785` |
| K-86 | P3 | `.env` support has never worked, and the example file has the wrong address | `main.dart:12-18`, `.env.example` |
| K-116 | P3 | Questions are saved as tasks. Workspace matching uses parts of words, so "IT" matches "fitness". Technical error text is shown to users | several |

### Reminders

| ID | Level | Problem | Where |
|---|---|---|---|
| K-60 | P2 | No single definition of an item's time, or of "overdue". This is the root of several issues above | [database.md](database.md#which-time-counts) |
| K-61 | P2 | Weekday rows of a weekly alarm drift onto the same day, so only some days return after a restore | `recurrence_resolver.dart:60-76` |
| K-62 | P2 | Reminders missed while the phone was off are marked as delivered, without telling the user | `reminder_scheduling_service.dart:452-457` |
| K-63 | P2 | An alarm set in the past rings at once. An alarm with no time is set for 30 minutes from now | `notification_service.dart:308-311`, `execute_ai_action_usecase.dart:40` |
| K-64 | P2 | Alarms do not follow a time-zone change | `notification_service.dart:79-91` |
| K-65 | P2 | Do Not Disturb replay does not work as designed | `reminder_scheduling_service.dart:525-530` |
| K-66 | P2 | Every resume reschedules everything. One bad item, or about 500 reminders, stops the rest | `reminder_scheduling_service.dart:223-240` |
| K-67 | P2 | MARK DONE and SNOOZE appear on briefings and error messages, where they mean nothing | `notification_service.dart:259,405` |
| K-68 | P2 | A task due in 15 to 30 minutes shows "Missed" as soon as it is saved | `reminder_scheduling_service.dart:287-303` |
| K-69 | P2 | Unticking a task, or moving it in triage, deletes its "30 minutes before" reminder | `day_agenda_view.dart:219-223` |
| K-70 | P2 | A duplicated item has no reminder, and loses its times, place, repetition and subtasks | `item_dao.dart:202-226` |
| K-71 | P2 | Nothing tells the user that notifications are blocked or that battery saving will stop them | whole app |
| K-72 | P2 | Reminders, nudges, overdue alerts and the briefing share one channel, with no switches. Muting one mutes all | `notification_service.dart:44-47` |
| K-73 | P2 | Recurring items can stay completed if the app is not opened on the right day | `recurring_task_reset_usecase.dart:35-71` |
| K-75 | P2 | "Remind me" with no date is saved without a reminder or a warning | `reminder_scheduling_service.dart:83` |
| K-83 | P2 | If the app dies while rewriting an item's reminders, they are gone for good. The resync skips items without rows | `reminder_scheduling_service.dart:327-387,437-439` |
| K-74 | P3 | The Reminders screen cannot be reached, and lists every item instead of reminders | `reminders_screen.dart` |
| K-117 | P3 | Nudges appear only while the user is already in the app. Lead-time reminders do not say when the item is due. There is no on/off switch for alarms | several |

### Data and storage

| ID | Level | Problem | Where |
|---|---|---|---|
| K-80 | P2 | Reset App Data leaves shared files and old exports, and hides a failed wipe | `settings_screen.dart:1087-1170` |
| K-81 | P2 | Export leaves out times, places, repetition, reminders and subtask links. There is no import | `settings_screen.dart:1032-1085` |
| K-82 | P2 | If the app is killed during its first start, the database can become unusable until app data is cleared. Rare | `app_database.dart:89-91` |
| K-84 | P2 | No migration tests or schema snapshots | `test/database/` |
| K-88 | P2 | Nothing is ever really deleted. "Moved to trash" points to a trash that does not exist, transcripts are stored twice, and shared content is stored even after DISCARD | `item_dao.dart:162-170`, `create_task_usecase.dart:104`, `process_shared_content_usecase.dart:85` |
| K-110 | P2 | Attachments are stored as a file path inside the notes. PDFs, audio and video cannot be opened | `share_receive_screen.dart:225-235` |
| K-85 | P3 | Upgrading from version 1 of the database loses data. Matters only if someone still has a July 2026 build | `app_database.dart:93-108` |
| K-87 | P3 | No index on the reminder and queue tables | `lib/database/tables/` |

### Home, items and workspaces

| ID | Level | Problem | Where |
|---|---|---|---|
| K-90 | P2 | The briefing's "Today at a glance" shows all-time totals | `morning_briefing_screen.dart:59-82` |
| K-91 | P2 | Notes and subtasks count as pending tasks. Subtasks survive when their parent is deleted | `item_dao.dart:24-28,86-106` |
| K-92 | P2 | Undated high-priority items push real deadlines off the urgent card and are marked overdue | `item_dao.dart:74`, `home_screen.dart:79-84` |
| K-93 | P2 | Items due between 11 PM and 1 AM, or at one minute to any hour, are listed as having no time | `home_providers.dart:187` |
| K-94 | P2 | Today's focus includes anything created today, even if it is due next month | `item_dao.dart:95-100` |
| K-95 | P2 | A database error looks like an empty day: "Nothing urgent. Good work." | `home_providers.dart:90-91,119-120,209-220` |
| K-104 | P2 | Deleting a note has no undo. Edits to a note are lost if Android closes the app | `notes_screen.dart:170-192`, `task_detail_screen.dart:741-926` |
| K-105 | P2 | "SYNCED" suggests a backup that does not exist | `sync_status_badge.dart:49-53` |
| K-106 | P2 | Workspaces cannot be renamed, recoloured, archived or deleted, although onboarding says they can | `workspace_options_sheet.dart` |
| K-107 | P2 | The Shared tab is always empty | `workspace_providers.dart:29-34` |
| K-108 | P2 | Priority, repetition, reminder, event times and place cannot be edited. A deadline cannot be removed | `task_detail_screen.dart` |
| K-109 | P2 | A task can be typed in only from inside a workspace | `workspace_detail_screen.dart:112` |
| K-111 | P2 | The "Default task reminder" setting is never used | `settings_screen.dart:570-607` |
| K-96 | P3 | The agenda flashes a spinner on each change | `home_providers.dart:142` |
| K-113 | P3 | Search stops at 30 unordered results and treats `%` and `_` as wildcards | `item_dao.dart:109-117` |
| K-114 | P3 | Smaller faults: date picker on old deadlines, day buttons on daylight-saving days, tabs rebuilt on each visit, a title-only note changed by opening it, a fixed 300 ms "Saving", subtasks deleted without undo, some screens with no way back | several |
| K-115 | P3 | Personal examples in the interface, such as "VIT", "GATE/IIT" and the author's name | `settings_screen.dart:31`, `workspace_list_screen.dart:42`, `create_workspace_modal.dart:38` |

### Look, language and accessibility

| ID | Level | Problem | Where |
|---|---|---|---|
| K-97 | P2 | Home overflows on 360 dp phones and with large text. Device | `aura_date_navigator.dart:80-169`, `home_screen.dart:124-125` |
| K-98 | P2 | Muted text, light-mode status colours and white button text fail contrast rules | [design-system.md](design-system.md#contrast) |
| K-99 | P2 | Screen readers cannot name most controls, and several touch targets are too small | whole app |
| K-100 | P2 | Text styles have no colour, so titles, body and labels look alike | `typography.dart` |
| K-101 | P2 | Light mode shows dark panels, on 86 lines in 17 files. The New Task sheet may show white text on white. Device | mainly `confirmation_box.dart`, `voice_capture_overlay.dart`, `manual_task_sheet.dart` |
| K-102 | P2 | The font is downloaded from Google on first use, and is missing if the first run is offline | `typography.dart:22` |
| K-103 | P2 | No translations, and the 24-hour clock setting is ignored | whole app |

### Android

| ID | Level | Problem | Where |
|---|---|---|---|
| K-120 | P2 | "Alarms" and "Notes" in the capture menu open whatever screen the running app was on | `AuraChannelRegistrar.kt:91-99` |
| K-121 | P2 | Each share leaks an activity and a receiver | `AuraChannelRegistrar.kt:21-49,273-303` |
| K-122 | P2 | The hidden capture engine stays in memory for everyone, even with the orb off | `MainActivity.kt:37-43` |
| K-123 | P2 | One failed restart turns the orb off at every later boot. It also disappears after each app update | `AuraOverlayService.kt:273-287`, `AndroidManifest.xml:114-117` |
| K-124 | P2 | The orb can end up off-screen after rotation. A back gesture that starts on it may open the app. Device | `AuraOverlayService.kt:106-233` |
| K-125 | P2 | The orb redraws constantly and uses battery. Not measured | `AuraOverlayService.kt:350-398` |
| K-126 | P2 | The orb's notification cannot be tapped and has no Hide button | `AuraOverlayService.kt:304-312` |
| K-127 | P2 | The ringtone picker can hang or crash | `MainActivity.kt:31,61-78` |
| K-128 | P2 | The notification icon is the launcher icon, which shows as a solid shape. Device | `notification_service.dart:94` |
| K-129 | P2 | The orb's service type needs approval from Google, and its description is one word | `AndroidManifest.xml:88-95` |
| K-130 | P2 | The first frame waits for time-zone and notification setup, for up to 8 seconds | `main.dart:20-31` |
| K-131 | P2 | An `http://` provider address is accepted without a warning and sends the key unencrypted | `settings_screen.dart:794-806` |
| K-132 | P3 | Other apps can open AURA on any of its screens or make it crash, and can make it copy its own files into its share cache. No data leaves the app | `AndroidManifest.xml:23-41`, `AuraShareActivity.kt:218-224` |
| K-133 | P3 | Unused `ACCESS_NOTIFICATION_POLICY`, and leftovers in the Gradle and R8 files | `AndroidManifest.xml:11`, `build.gradle.kts` |
| K-134 | P3 | Splash and theme mismatches, no themed icon, wrong shortcut category | `res/` |
| K-135 | P3 | The orb is indigo after a restart whatever the accent, and TalkBack may not be able to press it | `AuraOverlayService.kt:78-93,143-195` |

### Engineering

| ID | Level | Problem | Where |
|---|---|---|---|
| K-89 | P2 | No crash reporting or global error handler. Failures are printed to a log nobody sees | `main.dart` |
| K-140 | P2 | Tests do not cover the parts that are broken. All 85 pass with every P0 present | [development.md](development.md#what-the-tests-cover) |
| K-141 | P2 | `lucide_icons` is abandoned and `sqlite3_flutter_libs` is at end of life. Many packages are one or more major versions behind | `pubspec.yaml` |
| K-142 | P2 | Screens write to the database directly, so the same action behaves differently in different places | [code-standards.md](code-standards.md) |
| K-143 | P2 | Commit `22d3fd0` damaged file encodings and removed variables from strings. Review the whole commit | 10 files with a byte-order mark, 5 with garbled comments |
| K-144 | P2 | The licence is unclear: MIT in `LICENSE`, "all rights reserved" in `aura_identity.dart` | [decisions.md](decisions.md#open-decisions) |
| K-145 | P3 | A generated Gradle report is committed. The screenshots show an old interface | `android/build/reports/problems/`, `screenshots-by-ishan/` |
| K-146 | P3 | `aura_identity.dart` claims integrity checks that do not exist, and holds a personal email address. Nothing uses it | `lib/core/constants/aura_identity.dart` |

---

## What is already good

- The database setup handles several connections correctly, and the recent migrations are safe to repeat.
- There is one scheduling service, with stable and tested notification IDs. It only needs to be used everywhere.
- Startup jobs are isolated, so one failure does not stop the others.
- AI configuration errors are shown to the user, and the local fallback is announced.
- The API key goes in a header, never in a URL, and normally sits in encrypted storage.
- Deletions always need a tap.
- Only the components that must be open to other apps are, and signing secrets are kept out of git.
- Static analysis is clean, and the existing tests of rules and IDs are real tests.
