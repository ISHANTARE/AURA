# Database

SQLite through Drift, schema version 7, in the file `aura.db`. Android keeps other apps out of it. It is **not encrypted** separately.

Code: [app_database.dart](../lib/database/app_database.dart), [tables/](../lib/database/tables/), [daos/](../lib/database/daos/), [migrations/](../lib/database/migrations/).

## Rules

- IDs are text, made by the app. New ones are UUIDs.
- Times are milliseconds since 1970. They mean a moment, not a time on the clock. After a journey the app moves them, see [time zones](reminders-and-notifications.md#time-zones).
- Items and workspaces are hidden with `deleted_at` first and removed 30 days later.
- **Write items only through `ItemService`,** or their reminders go wrong. The DAOs read.

## Tables

```mermaid
erDiagram
  workspaces ||--o{ items : contains
  items ||--o{ items : "steps (parent_id)"
  items ||--o{ item_reminders : reminds
  items ||--o{ attachments : has
  items ||--o{ daily_logs : "done on"
  offline_queues
```

Reminders, attachments and daily logs go with their item.

| Table | Contents |
|---|---|
| `items` | Tasks, events, alarms, notes, and the steps of a task |
| `workspaces` | Named groups with a colour and an icon |
| `item_reminders` | Minutes before the time at which an item reminds. No row means silent |
| `attachments` | Files shared to AURA. The files are in `shared_media/` |
| `daily_logs` | The days on which a repeating item was completed |
| `offline_queues` | Words that wait: for a connection, or for the user |

### What kind of item

| Type | `category` | `kind` | Its time |
|---|---|---|---|
| Task | `reminder` | `task` | `deadline` |
| Event | `reminder` | `event` | `start_time`, `end_time` |
| Alarm | `alarm` | `generic` | `fire_at` |
| Note | `reminder` | `note` | none |

Do not read these columns in new code. `ItemType` and the extension in [item_time.dart](../lib/features/items/domain/item_time.dart) do it, and also understand what older versions wrote.

### Columns worth knowing

| Column of `items` | Meaning |
|---|---|
| `is_all_day` | A day without a time. The time is then the end of that day |
| `status` | `pending` or `completed`. A completed alarm is one that is switched off |
| `recurrence_rule` | `daily`, `DAYS:1,3,5` (1 is Monday) or `MONTHLY:31` |
| `snoozed_until`, `snoozed_due` | One extra reminder, and the occurrence it is about |
| `sound_uri` | Sound of an alarm. Null is the phone's alarm sound, empty is silence |
| `ai_transcript` | What the user said. Search finds it |

**A repeating item moves.** Its time is always the first occurrence that has not been completed. Completing it writes a row to `daily_logs` and moves the time on.

`offline_queues.status` is `pending`, `processing`, `review` (the user has to look), `settings` (the AI refused, so its settings need a look) or `failed` (after five attempts).

## Several connections

The app, the sheets and background work each open their own connection. Three things keep that safe:

1. `busy_timeout` is set first, so that everything after it waits for a locked file instead of failing.
2. Write-ahead logging lets one connection read while another writes.
3. **Every transaction takes the write lock before it reads.** SQLite fails at once, without waiting, if a transaction has read something and another connection writes before it does. `AppDatabase.transaction` therefore begins with a harmless write.

[two_connections_test.dart](../test/database/two_connections_test.dart) opens real files from two sides at once.

## Migrations

| Version | App | Change |
|---|---|---|
| 1 to 5 | before 2.2 | Development versions |
| 6 | 2.2 | Reminders and attachments in tables of their own, days without a time, seven unused tables dropped |
| 7 | 2.2 | `snoozed_due` |

Upgrades run in a transaction and can be repeated, because two connections can get there together and Android can end the app half-way.

`drift_schemas/` holds a snapshot of each version since 5. [migration_test.dart](../test/database/migration_test.dart) upgrades real old data and compares the result with a fresh database. Data of version 1 cannot be read. No build of it is known to be in use.

### Changing the schema

1. Edit the table, raise `schemaVersion`, and add `migrations/to_vN.dart`. It must be safe to run twice.
2. Generate the code:

```bash
dart run build_runner build --delete-conflicting-outputs
```

3. Save the new snapshot, and the helpers for the test:

```bash
dart run drift_dev schema dump lib/database/app_database.dart drift_schemas/
```

```bash
dart run drift_dev schema generate drift_schemas/ test/database/generated/
```

4. Add a case with real old data to the migration test.
5. Raise `_format` in [backup.dart](../lib/features/settings/domain/backup.dart) only if an older app could not read the new file.

## Backup files

`Backup` writes items, workspaces, reminders, completed days and waiting captures as JSON. Times are written twice, as a moment and as the time on the clock, so that 9 o'clock is still 9 o'clock on a phone in another time zone.

Importing adds to what is there. If an item exists already, the newer one wins. What was deleted here comes back, because that is why people import a backup. Waiting words that became an item since are left out.
