# Reminders and notifications

How an item with a time becomes an Android notification. Code: [lib/features/reminders/](../lib/features/reminders/) and [lib/features/alarms/](../lib/features/alarms/).

> **Repaired in December 2026, not yet tried on a phone.** Three receivers were missing from the Android manifest, so nothing that was scheduled ever arrived. They are back, and the notification buttons work in tests. Check both on a device before relying on them.

## The rule

**`ReminderSchedulingService` is the only code allowed to schedule or cancel an item's notifications.** Earlier versions had several competing paths, which dropped and doubled reminders.

Any change to an item's time, status or existence must be followed by a call to it:

| Change | Call |
|---|---|
| Created, time changed, reopened | `syncForItem(item)` |
| Completed or deleted | `cancelForItem(id)` |
| Snoozed | `snooze(item, target)` |

Several screens break this rule today (K-21, K-22). The fix is one item service that updates the database and the schedule together, so that a screen cannot forget half of it.

## From item to notification

1. **Find the time.** `fire_at`, else `start_time`, else `deadline`. With none, nothing is scheduled.
2. **Write rows** in `reminders_schedule`: one per lead time ("30 minutes before") plus one for the time itself. A weekly alarm gets one row per weekday.
3. **Check** whether exact alarms are allowed.
4. **Schedule** each row with Android through `flutter_local_notifications`.

| Case | Behaviour |
|---|---|
| In the future | Scheduled. Exact if allowed, otherwise Android may delay it |
| Reminder up to 15 minutes late | Shown at once as "Missed" |
| Reminder more than 15 minutes late | Skipped |
| Alarm in the past | Shown at once, however old (K-63) |

Only weekly alarms use a repeating Android schedule. Everything else is a single alarm, and the next one is set only when the app is opened.

## Channels

| Channel ID | Used for | Sound |
|---|---|---|
| `aura_reminders_v2` | Reminders, snoozes, briefing, nudges, overdue, offline results | Default notification sound |
| `aura_alarms_v2` | Alarms | Default notification sound, on the alarm volume |

Android fixes a channel's sound and importance when it is created. That is why the names end in `_v2`, and why the sound pickers in Settings and the alarm editor have no effect (K-23).

An alarm is a single notification sound. It does not keep ringing, wake the screen, or offer Stop and Snooze (K-10).

## Notification IDs

IDs come from a 32-bit FNV-1a hash of a text key, in [notification_ids.dart](../lib/features/reminders/domain/services/notification_ids.dart). Dart's own `hashCode` was dropped because it collided and is not stable between runs.

| Key | Used for |
|---|---|
| `rem:<row id>` | One reminder row |
| `item:<item id>:wd<1-7>` | One weekday of a weekly alarm |
| `snooze:<item id>` | An active snooze |
| `item:<item id>` | Cancelled only, for old schedules |

Fixed IDs: 10001 briefing, 10002 overdue, 10003 nudge, 10004 Do Not Disturb catch-up, 10005 offline review. The orb's service notification uses 1001.

**Do not change the hash without also changing the migration guard `notif_scheme_migrated_v2`.** The guard cancels everything once. Without it, old and new IDs would both fire. Tests pin the expected values.

There is an unused copy of this file in `lib/core/services/`. Delete it.

## Recurrence

| Rule | Written by | Treated as |
|---|---|---|
| `DAYS:1,3,5` (1 is Monday) | Alarm editor | Those weekdays |
| `SPECIFIC_DATE:yyyy-MM-dd` | Alarm editor | Once |
| `daily` | Manual task form, AI | Every day |
| `weekly`, `custom` | AI | **Every day**, which is wrong (K-16) |

Monthly, yearly, intervals and end dates are not supported. The item's own date never moves; only its reminder rows do. As a result, repeating items look overdue from the second day (K-18).

Once a day, when the app opens, `RecurringTaskResetUseCase` sets completed recurring items back to pending and writes a `daily_logs` row.

## Actions and taps

| User does | What should happen | Today |
|---|---|---|
| Taps a notification, app running | Opens the item | Works |
| Taps a notification, app closed | Opens the item | Opens Home (K-12) |
| MARK DONE | Completes the item and cancels its reminders | Works in tests |
| SNOOZE 30M | Reminds again 30 minutes after the press | Works in tests, but see K-20 |

Buttons run in a separate background isolate, with or without the app open. [notification_actions.dart](../lib/features/reminders/domain/services/notification_actions.dart) stores the press first and then applies it there. If that fails, the app applies it the next time it is opened.

## Snooze

30 minutes, 1 hour, tonight at 9 PM, tomorrow at 8 AM, or a custom time. Snoozing currently rewrites every reminder row of the item, which damages lead times and weekly alarms (K-20).

## Jobs that run when the app opens

| Job | Rule |
|---|---|
| Resync | Marks past rows as fired, moves recurring rows forward, schedules all future rows again |
| Morning briefing | Once a day. Default 7 AM, setting 5 to 10. Its text is written when it is scheduled, not when it is shown (K-14) |
| Nudge | One high-priority item. Not between 11 PM and 7 AM, at least 3 hours apart, at most 3 a day |
| Overdue summary | Once a day |

None of these run while the app is closed.

## Do Not Disturb

The plan was to collect reminders that fire during Do Not Disturb and replay them as one summary ([ADR-009](decisions.md#architecture-decisions)). It does not work as designed: the flag that marks such reminders is always false. A fallback lists everything due in the last 12 hours, but only if the app is still alive when Do Not Disturb ends (K-65). Android already keeps silenced notifications in the shade, so removing this feature is a fair option.

## Exact alarms

The app declares `SCHEDULE_EXACT_ALARM`. Android 14 and later deny it to new installs until the user allows it in system settings. Without it, reminders are scheduled inexactly and can arrive late. The Alarms screen shows a banner when this is the case.

`USE_EXACT_ALARM` was removed on purpose, because Google Play allows it only for apps whose core purpose is an alarm, timer or calendar.

## What happens when

| Event | Effect today |
|---|---|
| Phone restarts, or the app is updated | The plugin's receiver schedules everything again. Not tried on a phone |
| Force stop | All scheduled notifications are lost until the app is opened. This is how Android works |
| Time zone changes | Alarms keep the old zone's time (K-64) |
| Exact alarms switched off | Android cancels them. They return as inexact when the app is next opened |
| More than about 500 scheduled | Android refuses new ones, and the resync stops (K-66) |

## Tests

Covered: ID values, recurrence rules, basic scheduling, the notification buttons, and that the manifest declares the receivers. **No test checks that Android really delivers a notification.** Only a phone can show that.
