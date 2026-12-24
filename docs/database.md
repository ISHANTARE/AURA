# Database

SQLite through Drift, schema version 5, in `<app documents>/aura.db`. The database is plain SQLite. It is protected by Android's app sandbox and is **not encrypted**.

Definitions: [app_database.dart](../lib/database/app_database.dart), [tables/](../lib/database/tables/), [daos/](../lib/database/daos/).

## Rules

- Primary keys are text IDs created by the app. Most are UUIDs. Manual tasks use `task_<ms>`, notes `note_<ms>`, and subtasks `subtask_<ms>_<uuid>`.
- Timestamps are integers, epoch milliseconds, and mean an instant rather than a local clock time.
- Deleting sets `deleted_at`. Rows are never purged (K-88).
- Foreign keys are enforced on every connection.
- Only `items` has secondary indexes.

## One table for almost everything

Tasks, reminders, events, alarms, notes and subtasks are all rows in `items`. The code tells them apart by `category`, `kind` and `parent_id`.

| What | `category` | `kind` | Time column normally used |
|---|---|---|---|
| Task or reminder | `reminder` | `task` | `deadline` |
| Event | `reminder` | `event` | `start_time`, `end_time` |
| Alarm | `alarm` | `alarm` | `fire_at` |
| Note | `reminder` | `note` | none |
| Subtask | `reminder` | `task`, with `parent_id` set | none |

These values are plain strings with no enum or database check. The code also compares against `shared`, `cancelled` and `generic`, which nothing ever writes.

### Which time counts?

There is no single answer in the code today, and this causes several bugs (K-18, K-19, K-22, K-60).

| Used for | Order of preference |
|---|---|
| Scheduling notifications | `fire_at`, `start_time`, `deadline` |
| Home counts, overdue list, agenda day | `deadline`, `fire_at`, `start_time` |
| Agenda sorting and time label | `start_time`, `fire_at`, `deadline` |
| Detail screen label | `deadline`, `fire_at` |

## Tables

| Table | Purpose | Status |
|---|---|---|
| `items` | All user items | In use |
| `workspaces` | Named groups of items | In use |
| `reminders_schedule` | One row per scheduled notification of an item | In use |
| `notification_logs` | What was scheduled and when it fired | Written; its only reader can never find a match |
| `offline_queues` | Transcripts captured while offline | In use |
| `shared_contents` | Record of each share | Written, never read |
| `ai_actions_logs` | Record of each AI-created item | Written, never read |
| `daily_logs` | Completed or missed, per recurring item per day | Written, never read |
| `workspace_sections` | Sections inside a workspace | Never written |
| `notes` | Separate notes table | Never used; notes are `items` |
| `sync_queues` | Reserved for cloud sync | Never used |

### `items`

| Column | Type | Notes |
|---|---|---|
| `id` | text | Primary key |
| `workspace_id` | text, null | References `workspaces`. Subtasks and voice alarms have none |
| `section_id` | text, null | Never written |
| `title` | text | |
| `notes` | text, null | Shared files also append `[Attachment: <path>]` here |
| `parent_id` | text, null | Set on subtasks. No foreign key |
| `category`, `kind` | text | See above |
| `fire_at`, `deadline`, `start_time`, `end_time` | integer, null | Epoch milliseconds |
| `location` | text, null | Overloaded: an event's place, a shared URL, or an attachment path |
| `priority` | text | `high`, `medium` (default), `low` |
| `status` | text | `pending` (default), `completed` |
| `is_recurring` | bool | |
| `recurrence_rule` | text, null | See [reminders-and-notifications.md](reminders-and-notifications.md#recurrence) |
| `sound_uri` | text, null | Saved, but has no effect on the sound played (K-23) |
| `orb_source_app` | text, null | Never written |
| `ai_transcript` | text, null | The spoken text |
| `confidence` | real, null | The model's own confidence figure |
| `created_at`, `updated_at`, `deleted_at` | integer | |

Indexes: `(workspace_id, deleted_at)`, `(category, deleted_at)`, `(kind, deleted_at)`, `(status, priority, deleted_at)`, `fire_at`, `deadline`, `parent_id`.

### `workspaces`

`id`, `name`, `color_hex` (default `#C8FF00`), `icon_key` (default `custom`), `sort_order` (always 0), `created_by`, `is_archived`, `created_at`, `updated_at`, `deleted_at`. Nothing stops two workspaces from having the same name.

### `reminders_schedule`

`id`, `item_id` (cascade on delete), `offset_value`, `offset_unit`, `fire_at`, `has_fired`, `missed_dnd` (never written).

| `offset_value` | Meaning |
|---|---|
| Above 0 | A reminder that long before the item's time |
| 0 | The item's own time |
| -1, with unit `weekly` | One weekday of a weekly alarm |

### `offline_queues`

`id`, `type`, `content` (the transcript), `context_json` (unused), `status` (`pending`, `processed`, `failed`), `attempts`, `created_at`, `processed_at`. After five attempts a row becomes `failed`.

### Other tables

| Table | Columns |
|---|---|
| `notification_logs` | `id`, `reminder_id`, `scheduled_at`, `fired_at`, `was_dnd`, `replayed_at`, `user_dismissed`, `created_at` |
| `shared_contents` | `id`, `type`, `raw_path`, `raw_url`, `ocr_text`, `ai_summary`, `page_title`, `status`, `workspace_id`, `item_id`, `created_at`, `updated_at` |
| `ai_actions_logs` | `id`, `input_text`, `raw_response`, `parsed_json`, `confidence`, `action_taken`, `item_id`, `user_edited`, `created_at` |
| `daily_logs` | `id` (`<itemId>_<yyyymmdd>`), `item_id`, `log_date`, `status`, `done_at`, `created_at` |
| `workspace_sections` | `id`, `workspace_id`, `name`, `sort_order`, `created_by`, `is_archived`, timestamps |
| `notes` | `id`, `item_id`, `workspace_id`, `content`, `type`, `file_path`, `url`, timestamps |
| `sync_queues` | `id`, `entity_type`, `entity_id`, `operation`, `payload`, `status`, `attempts`, `created_at`, `synced_at` |

## Relationships

```mermaid
erDiagram
  workspaces ||--o{ items : contains
  items ||--o{ items : "parent_id (no FK)"
  items ||--o{ reminders_schedule : "cascade delete"
  reminders_schedule ||--o{ notification_logs : logs
  items ||--o{ daily_logs : history
  items ||--o{ ai_actions_logs : audit
  items ||--o{ shared_contents : source
```

Only `reminders_schedule` cascades. To delete rows by hand, delete `notification_logs` before `reminders_schedule`, or SQLite rejects the delete.

## Connections

Each Flutter engine opens its own connection on a background isolate. The settings below make that safe and must not be reordered:

1. `busy_timeout = 10000`, first, so that a locked database waits instead of failing.
2. Write-ahead logging, switched on only if it is not already active.
3. `synchronous = NORMAL`.
4. `foreign_keys = ON`.

This order fixed the "database is locked" errors of September 2026 (commit `21d47d2`). It protects the file. It does not make one engine's streams notice another engine's writes. `AppDatabase.refreshFromDisk()` does that, and the main app calls it whenever it comes to the front.

## Migrations

| Version | Date | Change |
|---|---|---|
| 1 | July 2026 | Separate `tasks`, `reminders`, `events` |
| 2 | August 2026 | Everything merged into `items` |
| 3 | 11 August 2026 | `items.parent_id` |
| 4 | 29 August 2026 | `items.sound_uri` |
| 5 | 8 September 2026 | Seven indexes on `items` |

Upgrades from version 3 onwards are safe to run and to repeat. Upgrades from version 1 create the new tables but copy no old data, and leave some old tables in a shape the current code cannot write to (K-85).

There are no migration tests and no saved schema snapshots (K-84). Add both before the first public release, because a failed migration is the likeliest way to lose a user's data.

### Changing the schema

1. Edit the table file, raise `schemaVersion`, and add an `if (from < N)` step that can run twice without harm.
2. Run `dart run build_runner build --delete-conflicting-outputs`.
3. Test the upgrade on a copy of a real database.

Before the first public release, unused tables and columns can be dropped freely. After it, each removal needs a migration.

## Reading and writing

Six DAOs: `ItemDao`, `WorkspaceDao`, `OfflineQueueDao`, `NotificationDao`, `SharedContentDao`, `DailyLogDao`. About 21 of their methods have no caller.

Two traps:

- `ItemDao.getById` and `watchById` also return deleted items.
- `ItemDao.hardDelete` looks like the right way to purge an item, but it breaks foreign keys and treats `location` as a file path to delete. Nothing calls it. Fix it or delete it before use.

Writing an item is not enough on its own. If its time, status or existence changes, its notifications must change too. See [reminders-and-notifications.md](reminders-and-notifications.md#the-rule).
