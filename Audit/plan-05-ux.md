# Implementation Plan 05 — UX & Accessibility

<!-- Maps to findings: UX-01 through UX-07 -->
<!-- Estimated effort: 5 days -->

---

## Task UX-T1: Add Permission Rationale Dialogs
**Priority: HIGH | Effort: 1 day | Owner: Flutter**

Create a unified `PermissionService` that wraps all permission requests with rationale UI.

### Steps
1. Create `lib/core/services/permission_service.dart`:
   ```dart
   class PermissionService {
     static Future<bool> requestMicrophoneWithRationale(BuildContext context) async {
       final status = await Permission.microphone.status;
       if (status.isGranted) return true;
   
       if (status.isDenied) {
         final confirmed = await showDialog<bool>(
           context: context,
           builder: (_) => AlertDialog(
             title: const Text('Microphone Access'),
             content: const Text(
               'AURA uses your microphone to capture voice commands. '
               'This is the core feature of the app — without it, '
               'you can only use text input.',
             ),
             actions: [
               TextButton(
                 onPressed: () => Navigator.pop(context, false),
                 child: const Text('Not Now'),
               ),
               FilledButton(
                 onPressed: () => Navigator.pop(context, true),
                 child: const Text('Allow Microphone'),
               ),
             ],
           ),
         );
         if (confirmed != true) return false;
       }
   
       if (status.isPermanentlyDenied) {
         // Show "Open Settings" dialog
         await showDialog(
           context: context,
           builder: (_) => AlertDialog(
             title: const Text('Microphone Blocked'),
             content: const Text(
               'You previously denied microphone access. '
               'Open Settings to enable it.',
             ),
             actions: [
               FilledButton(
                 onPressed: () {
                   openAppSettings();
                   Navigator.pop(context);
                 },
                 child: const Text('Open Settings'),
               ),
             ],
           ),
         );
         return false;
       }
   
       final result = await Permission.microphone.request();
       return result.isGranted;
     }
   
     static Future<bool> requestNotificationsWithRationale(BuildContext context) async {
       // Similar implementation for POST_NOTIFICATIONS
       // Explain: "AURA uses notifications to alert you about tasks, reminders, and alarms."
     }
   
     static Future<bool> requestOverlayWithRationale(BuildContext context) async {
       // For SYSTEM_ALERT_WINDOW (overlay) — this opens a system settings page
       // Explain: "The floating AURA orb requires special overlay permission."
     }
   }
   ```
2. Replace all raw `Permission.microphone.request()` calls in `CaptureOverlayScreen` and `OnboardingScreen` with `PermissionService.requestMicrophoneWithRationale(context)`.
3. Test all three permission states: not requested, denied, permanently denied.

### Definition of Done
- [ ] All 3 permission types have rationale dialog
- [ ] "Permanently denied" state shows "Open Settings" dialog
- [ ] Tested on fresh install on Android 13+ device

---

## Task UX-T2: Improve API Key Onboarding Step
**Priority: HIGH | Effort: 4h | Owner: Flutter**

### Steps
1. In `OnboardingScreen` step 3 (AI Engine), add detection:
   ```dart
   final hasKey = await ref.read(secretStoreProvider)
       .read('gemini_api_key')
       .then((k) => k != null && k.isNotEmpty);
   ```
2. Improve the step visual:
   - Show provider logos/cards (Gemini, OpenRouter, Groq, Local)
   - Show what feature is unlocked with each
3. Replace bare "Skip" with:
   ```dart
   TextButton.icon(
     onPressed: () async {
       final confirmed = await showDialog<bool>(
         context: context,
         builder: (_) => AlertDialog(
           title: const Text('Skip AI Setup?'),
           content: const Text(
             'Without an AI key, voice capture uses an offline rule-based parser. '
             'It handles basic commands but cannot understand complex natural language. '
             'You can add a key anytime in Settings > AI Engine.'
           ),
           actions: [
             TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Go Back')),
             FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Skip for Now')),
           ],
         ),
       );
       if (confirmed == true) _goToNextStep();
     },
     icon: const Icon(LucideIcons.alertCircle),
     label: const Text('Skip — Limited mode'),
   );
   ```
4. After skipping, show a `MaterialBanner` on HomeScreen until a key is configured.

### Definition of Done
- [ ] Skip button shows warning dialog
- [ ] MaterialBanner shown after skip
- [ ] Banner dismissed once API key is set
- [ ] Provider card UI implemented

---

## Task UX-T3: Implement EmptyStateWidget
**Priority: MEDIUM | Effort: 1.5 days | Owner: Flutter**

### Steps
1. Create `lib/core/widgets/empty_state_widget.dart`:
   ```dart
   class EmptyStateWidget extends StatelessWidget {
     final IconData icon;
     final String title;
     final String subtitle;
     final String? actionLabel;
     final VoidCallback? onAction;
   
     const EmptyStateWidget({
       required this.icon,
       required this.title,
       required this.subtitle,
       this.actionLabel,
       this.onAction,
       super.key,
     });
   
     @override
     Widget build(BuildContext context) {
       return Center(
         child: Padding(
           padding: const EdgeInsets.all(32),
           child: Column(
             mainAxisSize: MainAxisSize.min,
             children: [
               Icon(icon, size: 64, color: Theme.of(context).colorScheme.outline),
               const SizedBox(height: 16),
               Text(title, style: Theme.of(context).textTheme.titleLarge),
               const SizedBox(height: 8),
               Text(subtitle,
                 textAlign: TextAlign.center,
                 style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                   color: Theme.of(context).colorScheme.outline,
                 )),
               if (actionLabel != null) ...[
                 const SizedBox(height: 24),
                 FilledButton(onPressed: onAction, child: Text(actionLabel!)),
               ],
             ],
           ),
         ),
       );
     }
   }
   ```
2. Add to all screens with empty states:

| Screen | Icon | Title | Subtitle | Action |
|---|---|---|---|---|
| HomeScreen | `LucideIcons.sparkles` | "Ready to capture?" | "Tap the orb to add your first task" | null |
| WorkspaceListScreen | `LucideIcons.folderOpen` | "No workspaces yet" | "Create your first workspace" | "Create Workspace" |
| AlarmsScreen | `LucideIcons.alarm` | "No alarms set" | "Say 'set alarm for 7am' to add one" | null |
| NotesScreen | `LucideIcons.pencil` | "Nothing noted yet" | "Speak a quick thought to save it here" | null |
| RemindersScreen | `LucideIcons.bellOff` | "No reminders" | "Upcoming reminders will appear here" | null |

### Definition of Done
- [ ] `EmptyStateWidget` component created
- [ ] All 5 screens show appropriate empty state
- [ ] Widget test added for `EmptyStateWidget`

---

## Task UX-T4: Add Accessibility Semantics
**Priority: MEDIUM | Effort: 1 day | Owner: Flutter**

### Steps
1. Audit all `IconButton` usages in the app:
   ```bash
   grep -r "IconButton(" lib/ --include="*.dart"
   ```
2. For each icon-only button, ensure it has a `tooltip`:
   ```dart
   // Before
   IconButton(icon: Icon(LucideIcons.trash), onPressed: onDelete)
   
   // After
   IconButton(
     icon: Icon(LucideIcons.trash),
     onPressed: onDelete,
     tooltip: 'Delete task',  // Required for TalkBack
   )
   ```
3. For the capture mic button, add explicit `Semantics`:
   ```dart
   Semantics(
     button: true,
     label: 'Capture voice command',
     child: GestureDetector(onTap: _startCapture, child: OrbWidget()),
   )
   ```
4. Enable TalkBack on a test device and navigate through all primary screens.
5. Verify screen reader announces all interactive elements correctly.

### Definition of Done
- [ ] All `IconButton`s have `tooltip` set
- [ ] Capture orb has Semantics wrapper
- [ ] TalkBack navigation test completed without silent elements

---

## Task UX-T5: Add Haptic Feedback
**Priority: LOW | Effort: 2h | Owner: Flutter**

### Steps
1. Add haptic calls at key interaction points:
   ```dart
   // lib/features/capture/presentation/capture_overlay_screen.dart
   // When mic button tapped (start capture)
   HapticFeedback.mediumImpact();
   
   // When task is confirmed
   HapticFeedback.lightImpact();
   
   // When task is deleted
   HapticFeedback.heavyImpact();
   
   // lib/features/home/presentation/bento_grid.dart
   // When bento cell long-pressed
   HapticFeedback.selectionClick();
   ```
2. Ensure `HapticFeedback` is imported from `package:flutter/services.dart`.

### Definition of Done
- [ ] Haptic feedback fires on mic tap, task confirm, task delete
- [ ] Feedback feels natural and not excessive (test on physical device)
