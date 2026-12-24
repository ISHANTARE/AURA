# Features

What each screen does today, and what is missing. Voice capture and sharing are in [capture-and-ai.md](capture-and-ai.md). Reminders are in [reminders-and-notifications.md](reminders-and-notifications.md).

## Onboarding

Five slides, shown until `onboarding_complete` is set.

| Slide | Content | Button |
|---|---|---|
| 1 Welcome | Name, two characters or more | GET STARTED |
| 2 Permissions | Overlay, microphone, notifications, exact alarms, and a link to the privacy policy. The microphone button asks for [consent](capture-and-ai.md#consent) first | CONTINUE |
| 3 AI setup | Optional Gemini API key | None. The user has to swipe |
| 4 Workspaces | Six suggestions; Personal and Work are preselected | CONTINUE, which ends onboarding |
| 5 Try it now | A picture of the orb that does not respond | OPEN AURA, reachable only by swiping |

"Skip" is always visible and saves the same things as finishing. The missing button and unreachable slide are K-38.

## Home

The daily view. From top to bottom:

1. Greeting, date, sync badge, search and settings.
2. Three counts: today pending, today done, overdue. The first two filter the day. Overdue opens the triage sheet.
3. The first two urgent items, and a voice capture button.
4. A day picker with Pending and Done filters.
5. The agenda for that day, split into "Scheduled & timed" and "Anytime".

An item belongs to the day of its `deadline`, else `fire_at`, else `start_time`. Items with no date appear on the day they were created.

**Overdue on Home** means pending and due before today. The urgent card, the briefing and the overdue notification use "due before now" instead, so their numbers can differ (K-60).

**Triage sheet:** Today, +1 Day, or Done for each overdue item. It harms alarms (K-19).

**Sync badge:** shows the offline capture queue. There is no cloud sync, so "SYNCED" is misleading (K-105).

## Morning briefing

Greeting, counts, the first five focus items and the first three urgent ones. It opens only from the briefing or overdue notification. "Today at a glance" shows all-time totals, not today's (K-90).

## Item detail

One screen for tasks, events, alarms and notes.

| Tab | Contents |
|---|---|
| Details | Title (editable), tags, deadline (editable), attachment, mark done, snooze |
| Subtasks | Add, tick, delete |
| Notes | Free text, saved on each keystroke |

Priority, recurrence, reminder time, event times and place cannot be changed after creation, and an event's start time is not shown (K-108).

The menu offers Share (title only), Duplicate, Move to workspace, and Delete. Delete shows a confirmation, removes the item, and then fails to close the screen or cancel the reminder (K-39).

Notes use a simpler title-and-body editor on the same route.

## Creating a task by hand

A sheet with title, workspace, priority, deadline, notes, reminder time and a daily repeat switch. It opens only from inside a workspace (K-109).

## Alarms

A list of alarms with edit and delete. The editor sets time, title, weekdays or a specific date, and a sound. There is no on/off switch. A banner appears when exact alarms are not allowed.

## Notes

Items of kind `note`, sorted by last edited, created or title. The bin icon deletes at once, without undo (K-104).

## Workspaces

A grid of workspaces with a count of open items. Inside one: Pending, Completed and Shared tabs, and a button to add a task.

- **Rename, recolour, archive and delete are missing.** The menu exists in `workspace_options_sheet.dart`, but nothing opens it (K-106). The only way to delete a workspace is by voice.
- **The Shared tab is always empty**, because shared items are saved as tasks (K-107).
- The icon chosen when creating a workspace is stored but never shown.

## Search

Matches title, notes and transcript as you type. Chips filter tasks, events and notes. Limited to 30 unordered results (K-113).

## Settings

| Setting | Works? |
|---|---|
| Name | Yes |
| Accent colour (five) and dark or light theme | Yes. No "follow system" |
| Show or hide the orb | Until the next launch (K-41) |
| Alarm ringtone, notification sound | **No effect** (K-23) |
| Default task reminder | **No effect** (K-111) |
| Briefing hour, 5 to 10 | From the next daily scheduling |
| Voice language (13) | Yes |
| AI provider, base URL, model, key | Yes. One key is shared by all providers (K-59) |
| Voice and AI consent | Yes. Switching it on shows the full explanation again |
| Privacy policy | Opens the text bundled with the app |
| Archived workspaces | Always empty |
| Export data | Partial JSON. There is no import (K-81) |
| Reset app data | Clears the database, preferences and key. Leaves shared files and old exports (K-80) |

Missing: open-source licences, feedback contact, permission status, and switches for the briefing, nudges and overdue alerts.

## Built but not connected

| Code | State |
|---|---|
| Workspace menu, workspace card | No caller |
| Workspace sections | Table and methods exist, no screen |
| Second snooze sheet | No caller |
| Reminders screen | Route exists, nothing links to it |
| Daily completion history (`daily_logs`) | Written, never shown |
| AI action log (`ai_actions_logs`) | Written, never shown |
| Four Home cards: Focus, Next up, Habits, Workspaces | No caller |

Each one needs a decision: connect it or delete it. The full list is in [code-standards.md](code-standards.md#dead-code).

## Planned earlier, never built

Kept from the original product notes as ideas, not commitments: reminder templates by type of item, repeat reminders after a dismissal, a briefing time learned from phone use, focus hours, semantic search, duplicate detection, a home-screen widget, week and month views, and voice-note playback.
