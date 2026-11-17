# Part 05 — UX & Accessibility Findings

<!-- Audit scope: onboarding, error states, permission UX, empty states, a11y -->

---

## Finding UX-01 — Missing Permission Rationale UI
**Severity: HIGH (Beta Blocker)**

AURA requires three permissions that Android 13+ users must explicitly grant:
- `RECORD_AUDIO` (microphone, for voice capture)
- `POST_NOTIFICATIONS` (for all reminders and alarms)
- `SYSTEM_ALERT_WINDOW` (for the floating orb overlay)

None of these permissions have a user-facing "rationale dialog" that explains WHY the permission is needed before the system dialog appears. On Android 13+, if a user denies `POST_NOTIFICATIONS` on first launch (very common), all reminders and alarms silently fail with no further prompts.

**Impact:** Beta testers who tap "Don't Allow" on microphone will find voice capture completely broken with no guidance. This is the core feature of the app.

**Required Fix:**
```dart
// Before requesting RECORD_AUDIO
if (await Permission.microphone.isDenied) {
  await showDialog(
    context: context,
    builder: (_) => AlertDialog(
      title: Text('Microphone Access'),
      content: Text('AURA uses your microphone to capture voice commands. '
          'Without it, voice capture cannot work.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel')),
        FilledButton(onPressed: () async {
          Navigator.pop(context);
          await Permission.microphone.request();
        }, child: Text('Allow')),
      ],
    ),
  );
}
```
Implement for all three permissions.

---

## Finding UX-02 — API Key Setup Step Is Skippable in Onboarding
**Severity: HIGH**

The onboarding wizard has a 5-step flow. The AI engine (API key) setup step appears to be optional/skippable based on the architecture, since the app falls back to `LocalIntentParser`. However, the `LocalIntentParser` produces mediocre results compared to the LLM.

**The problem:** A new user skips the API key step, tries voice capture, gets poor results from the offline parser, and concludes AURA is a bad app — never knowing AI was available.

**Required Fix:**
1. Make the API key step visually prominent (not just a text field — show provider logos, expected quality).
2. Add a "Skip for now (limited AI mode)" button with an explicit warning banner.
3. After skipping, show a persistent in-app banner until an API key is configured.

---

## Finding UX-03 — Missing Empty States for Most Screens
**Severity: MEDIUM**

For a first-time user, the following screens will show empty content with no guidance:

| Screen | Current Empty State | Required |
|---|---|---|
| `HomeScreen` (BentoGrid) | Unknown (not tested) | "Tap the orb to capture your first task" illustration |
| `WorkspaceListScreen` | Unknown | "Create your first workspace" CTA |
| `AlarmsScreen` | Unknown | "No alarms set. Use voice capture to add one." |
| `NotesScreen` | Unknown | "Speak a quick note to save ideas here." |
| `RemindersScreen` | Unknown | "No upcoming reminders." with time illustration |

**Impact:** Empty screens feel broken and confusing to new users.

**Required Fix:** Implement `EmptyStateWidget` with illustration, headline, and CTA for each screen listed above.

---

## Finding UX-04 — No Loading Skeleton Screens
**Severity: MEDIUM**

Riverpod `StreamProvider`s display a loading state (`AsyncValue.loading`) during initial database reads. There are no skeleton loading screens — the UI either shows nothing or potentially an unhandled error state during the 100-300ms initial DB load.

**Required Fix:** Implement `Shimmer` or custom skeleton loaders for `BentoGrid` cells and `WorkspaceListScreen` workspace cards during `AsyncValue.loading`.

---

## Finding UX-05 — No Accessibility Labels on Custom Canvas Widgets
**Severity: MEDIUM**

The floating Canvas Orb (`AuraOverlayService`) is drawn using `Canvas` APIs in Kotlin. Custom canvas drawings have no accessibility tree. Screen reader users (TalkBack) cannot interact with or identify the orb.

Additionally, icon-only buttons (if using `IconButton` with `Lucide` icons) may lack `Semantics` wrappers or `tooltip` properties, making them unidentifiable by screen readers.

**Required Fix:**
1. In Kotlin `AuraOverlayService`, the overlay view is not a standard Android View — add `accessibilityDelegate` or use a `FloatingActionButton`-style accessible view as the click target.
2. In Flutter, wrap all icon-only `IconButton`s in `Tooltip` and ensure `Semantics(label: 'Capture voice command')` is set.

---

## Finding UX-06 — Missing Haptic Feedback on Critical Actions
**Severity: LOW**

The floating orb tap (launching capture) and task confirmation have no haptic feedback. The app already uses an OLED-first dark design aesthetic — tactile feedback is a natural complement to the premium feel.

**Required Fix:**
```dart
// On orb tap (in Flutter capture overlay open)
HapticFeedback.mediumImpact();

// On task creation confirmation
HapticFeedback.lightImpact();

// On destructive actions (delete)
HapticFeedback.heavyImpact();
```

---

## Finding UX-07 — No System Font Size or Dynamic Color Adaptation
**Severity: LOW**

The app uses fixed `google_fonts` (Inter/Outfit) with hardcoded sizes. Users who set a large font size in Android Accessibility Settings will have text clipped or overflow `BentoGrid` cells, as the sizes are not using `MediaQuery.textScaler`.

**Required Fix:**
- Review all `Text` widgets in `BentoGrid` cells, cards, and the briefing screen for text overflow on `textScaleFactor >= 1.5`.
- Use `TextOverflow.ellipsis` or `FittedBox` in space-constrained cells.
- Consider respecting Android 12+ Dynamic Color (Material You) as a future opt-in theme.
