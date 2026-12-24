# Code standards

What clean, minimal and modern code means for this project, and how far the code is from it. Counts are for commit `5cae9f7`, 24 December 2026. Issue IDs refer to [known-issues.md](known-issues.md).

## Where the code stands

`flutter analyze` is clean, but only with the default rules. Stricter rules, run on a copy, report:

| Finding | Count |
|---|---|
| Relative imports that should be package imports | 362 |
| Missing trailing commas | 169 |
| Redundant arguments | 130 |
| Futures nobody waits for (`discarded_futures`) | 98 |
| Imports out of order | 86 |
| `catch` without an error type | 81 |
| Unawaited futures | 38 |
| Dynamic calls | 7 |

Fix the futures and the `catch` blocks by hand, because they hide real bugs such as K-39. The rest is mostly automatic with `dart fix` and `dart format`.

## Standards

### Structure

1. **Widgets show state and send intentions.** They do not touch DAOs, plugins or preferences. Six or more widget files break this today.
2. **One service owns each rule.** Completing, reopening, deleting, rescheduling and snoozing an item belong in one `ItemActions` service that changes the database and the schedule together. This one change removes the cause of K-19 to K-22, K-39, K-69 and K-70.
3. **One answer to "when is this item?"** A single function gives an item's effective time, and one gives "overdue". Everything else calls them (K-60).
4. **Imports point one way:** presentation, then domain, then data. Seven domain files import data today, and there are two import cycles, of 13 and 19 files. Moving `Routes` out of `app_router.dart` breaks the larger one.
5. **No empty folders and no code kept for later.** Git keeps the history.

### Dart

1. Enums or sealed classes instead of strings for `kind`, `category`, `status`, `priority` and intent types.
2. One sealed capture state that carries a session ID, so that late results can be ignored (K-27, K-28).
3. `Notifier` and `AsyncNotifier` for new providers. Move old `StateNotifier` classes when you touch them.
4. Never an empty `catch`. Catch the type you expect, and show or record the failure. There are 32 `catch (_)` blocks in `lib`.
5. After an `await`, check `context.mounted` before using the context.
6. Comments explain why, not what. No comments that cite deleted documents or old audit numbers.

### Platform channels

1. One typed definition for both sides, ideally generated with Pigeon. The two halves of the speech channel no longer match (K-24).
2. Native failures return an error, never a false success.

### Interface

The rules are in [design-system.md](design-system.md#rules-for-new-ui).

### Tests and delivery

1. Every fixed bug gets a test that fails without the fix.
2. Test the parts that connect: the merged manifest, migrations, the notification action round trip, the capture state machine.
3. CI runs on the working branch with one fixed Flutter version: generate code, check formatting, analyse, test, and build the Android release.
4. Generated files are all committed. CI fails if they are out of date.

## Dead code

Fifteen files, 1,311 lines, cannot be reached from any `main()` route:

| Area | Files |
|---|---|
| `core` | `aura_identity.dart`, `durations.dart`, `aura_failure.dart`, `core/services/notification_ids.dart` |
| `features/home` | `floating_orb.dart` |
| `features/reminders` | `reminder_providers.dart`, `snooze_bottom_sheet.dart` |
| `features/tasks` | `search_usecase.dart`, `task_detail_providers.dart`, `task_deadline_card.dart`, `task_stats_bento.dart` |
| `features/workspaces` | `workspace_models.dart`, `workspace_card.dart`, `workspace_options_sheet.dart` |
| `platform` | `dnd_channel.dart` |

Also unused:

- About 470 lines of old cards in `home_bento_cells.dart:229-697`.
- 21 DAO methods.
- The tables `notes`, `sync_queues` and `workspace_sections`, which nothing writes, and `ai_actions_logs`, `daily_logs` and `shared_contents`, which nothing reads.
- The `/reminders` screen, `flutter_dotenv` and `.env.example`.
- `android/build/reports/problems/problems-report.html`, a generated file that is committed.

Before deleting, decide on two of them. `workspace_options_sheet.dart` is the missing rename and delete menu (K-106), so connect it instead. `daily_logs` holds habit history that a future screen could show.

## Order of clean-up

1. Repair the encoding and string damage from commit `22d3fd0` (K-143).
2. Get CI running, so that every later step is checked.
3. Delete the dead code. This is the cheapest improvement, and it makes the rest easier to read.
4. Add the item service and the effective-time function, with tests.
5. Replace strings with enums.
6. Turn on the stricter lint rules one at a time, each in its own commit.

Do not mix clean-up with bug fixes in one commit.
