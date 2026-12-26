# Reminders and notifications

How an item with a time becomes a notification or a ringing alarm.

Dart decides **what** comes **when**: [features/reminders](../lib/features/reminders/). Kotlin keeps it with Android and shows it: [alerts](../android/app/src/main/kotlin/com/aura/aura/alerts/).

## The idea

`planAlerts` in [alert_planner.dart](../lib/features/reminders/domain/alert_planner.dart) is a pure function. It gets all items, the time and the settings, and returns the complete list of alerts that the phone should hold. `AlertSync` sends that list to Android, which replaces the old one.

So there is no "add" and no "cancel" to forget. If one call is missed, the next one repairs it. `ItemService` plans again after every change.

```mermaid
sequenceDiagram
  participant S as ItemService
  participant D as AlertSync, planAlerts
  participant K as AlertScheduler
  participant A as Android
  S->>D: something changed
  D->>K: complete list of alerts
  K->>A: set new alarms, cancel old ones
  A->>K: it is time
  K->>K: notification, or AlarmRingService
  K->>D: once a day, and after a button: plan again
```

## What is planned

| Alert | When |
|---|---|
| Reminder | The chosen minutes before the time. A day without a time counts as 9 in the morning |
| Alarm | At its time, always |
| Snoozed | One extra, 10 minutes or 1 hour after the button, or at a chosen time |
| Morning summary | Each of the next 7 mornings that has something in it |
| Forgotten task | An important task without a date, every second afternoon at most, after two quiet days |

- **Late choice.** "30 minutes before" something that is due in 20 minutes reminds when it is due. For a repeating item this holds for its next day only.
- **Repeating.** Weekly rules are repeated by Kotlin without the app, with the same text each time. So the text says "in 2 days" and never names a date. For monthly ones, three occurrences are planned ahead.
- **Limit.** Android allows 500 alarms for each app. AURA plans the next 400.

## When it is time

| Situation | What happens |
|---|---|
| Reminder | A notification with Done, In 10 min and In 1 hour |
| Alarm | Rings and vibrates until Stop or Snooze, for 10 minutes at most. Opens over the locked screen |
| Nobody reacts to an alarm | "Missed alarm" |
| More than 10 minutes late, for example because the phone was off | A reminder says when it was due, or when it is due if that is still ahead. An alarm shows "Missed alarm" |
| Exact alarms are not allowed | Android may take up to an hour. An alarm then still rings up to 75 minutes late |
| Android refuses the ringing service | The notification itself rings and repeats, with the same buttons. Android removes it after 10 minutes, and AURA shows "Missed alarm" |
| AURA is ended or updated, or the phone restarts, while an alarm rings | It rings again within a minute, or as soon as the phone is on, until its 10 minutes are over. After that it is shown as missed |
| Notifications are not allowed | An alarm rings for one minute. Opening AURA shows Stop |
| Two alarms at once | The second takes over, the first is shown as missed |
| A phone call | The alarm is quiet |
| Do Not Disturb | Android keeps reminders silent. When it ends, one notification lists what is still waiting |

The sound of an alarm is the chosen one, else the phone's alarm sound, else its ringtone, else one that comes with AURA. Before the first unlock after a restart, only some of these can be read. Reminders use the sound of their notification channel, which the user changes in the phone's settings.

## Buttons on notifications

Kotlin acts at once and writes the press down in `AlertStore`. Dart applies it to the database when it runs next: in the open app, or in an engine without a screen that `BackgroundWork` starts. A press is only crossed off when it has been saved, so nothing is lost if Android ends the app.

"Done" names the occurrence it is about. Pressed on Tuesday for Monday's reminder, it completes Monday.

## After a restart, an update, a force stop

| Event | What happens |
|---|---|
| Restart | Everything is set again, even before the first unlock. The plan is kept in storage that Android opens early |
| Update of AURA, or a change of the clock | Everything is set again |
| "Alarms & reminders" switched off | Android removes all exact alarms and tells nobody. One alarm that needs no permission follows each alert and sets everything again |
| Force stop | Nothing comes until AURA is opened. Android offers no way around it |
| Battery use "Restricted" | Android holds back reminders. Alarms still ring. After a restart, Android 13 and later do not wake AURA, so alarms come back only once it is opened. Home and Settings say so |

## Time zones

7 o'clock stays 7 o'clock. When the phone changes its zone, `followTimeZone` moves every saved time so that the clock shows the same, and plans again. The new zone is confirmed only after the database has been changed.

- **Going east,** the clock skips some hours. What lay in them is planned in the past, so Android delivers it at once as late.
- **Going west,** a one-time alarm that has rung stays off, although its time comes a second time. What repeats, and reminders for what is still open, come at that time again.

A time that does not exist on the day the clocks go forward comes one hour later (K-148).

## Channels

| ID | For | Sound |
|---|---|---|
| `reminders` | Reminders and missed alarms | The phone's notification sound |
| `alarms` | Ringing alarms | None. The service plays it |
| `alarms_backup` | Alarms when the service is refused | The phone's alarm sound |
| `alarms_backup_silent` | The same for an alarm without a sound. Created when it is needed | None, it vibrates |
| `briefing`, `nudges` | Morning summary, forgotten tasks | The phone's notification sound |
| `aura_overlay_channel` | The floating button | None |

Android fixes sound and importance when a channel is created. To change one, use a new ID and delete the old channel in `AlertNotifier`.

## Permissions

| Permission | Asked | Without it |
|---|---|---|
| Notifications (Android 13) | In onboarding, or with the first item that reminds | Nothing is shown. Alarms ring for one minute. If AURA is open, it shows the ringing screen |
| Alarms & reminders (Android 12) | In onboarding, or with the first alarm | Up to an hour late |
| Full-screen alerts (Android 14) | In Settings | An alarm shows a notification instead of a full screen |

After a no, Home and Settings explain what is missing. AURA does not ask again by itself.

## Tests

[alert_planner_test.dart](../test/features/reminders/alert_planner_test.dart) checks the plan and [alert_sync_test.dart](../test/features/reminders/alert_sync_test.dart) the hand-over. [AlertTest.kt](../android/app/src/test/kotlin/com/aura/aura/alerts/AlertTest.kt) checks when a repeating alert comes again. **Whether an alarm really rings can only be seen on a phone.** The list is in [development.md](development.md#testing-on-a-phone).
