# Code standards

Short, clear code with one place for each rule. The code follows these today. Keep it so.

## Structure

1. **One owner for each rule.** The table is in [architecture.md](architecture.md#one-owner-for-each-rule). If a second place needs the answer, it asks the owner.
2. **Items change only through `ItemService`.** Never write a DAO call into a screen.
3. **Rules are pure functions.** What an item means, what comes when, what a sentence says: input in, answer out, no database, no clock. The time is always passed in.
4. **No folder and no code for later.** Git remembers what was deleted.

## Dart

1. Enums and sealed classes instead of strings. Strings from the database are translated in one place, such as `ItemType`.
2. After an `await`, check `context.mounted` or `mounted` before using a context.
3. No empty `catch`. Say it, log it, or write in one line why it does not matter.
4. Buttons run through `attempt` or `changeWithUndo`, so that a failure is shown.
5. A second tap must not do something twice. Block the button while it runs, or make the action safe to repeat.
6. No `watch().first`. Drift queries are `Selectable`: `.get()` once, `.watch()` to follow.

## Kotlin

1. Alert work runs on `AlertScheduler.worker`, one after the other.
2. If something fails, answer with an error. Never pretend that it worked.
3. Whatever comes from another app is limited in size and never decides which code runs.
4. Every call that newer Android versions may refuse is caught, and there is a plan B.

## Comments

A comment says **why**, or what a reader would get wrong. It does not repeat the code. No numbers of old audits, no names of deleted files, no commented-out code.

## Words for the user

The rules are in [design-system.md](design-system.md#words).

## Tests

1. **A bug gets a test first,** which fails for the right reason. Then the fix.
2. Test what the user sees. The tests in [test/app](../test/app/) start the whole app with a pretended phone and tap on buttons.
3. Pretend only the outside: Android, the network, the clock. Never our own code.
4. A green run does not prove that an alarm rings. See [development.md](development.md#testing-on-a-phone).

## Before a commit

```bash
dart format lib test
```

```bash
flutter analyze
```

```bash
flutter test
```

One topic for each commit. Clean-up and fixes go into separate ones. The page in `docs/` that describes it changes with the code.
