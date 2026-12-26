import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../data/alerts_channel.dart';

final alertsChannelProvider = Provider((ref) => const AlertsChannel());

/// What Android allows. Read again whenever the app comes back, because the
/// user changes it outside the app.
final alertStatusProvider =
    AsyncNotifierProvider<AlertStatusNotifier, AlertStatus>(
        AlertStatusNotifier.new);

class AlertStatusNotifier extends AsyncNotifier<AlertStatus> {
  @override
  Future<AlertStatus> build() {
    final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
    ref.onDispose(listener.dispose);
    return ref.watch(alertsChannelProvider).status();
  }

  /// Asks for permission to notify. Opens the settings instead if Android does
  /// not ask, because the user said no for good or switched it off there.
  Future<void> allowNotifications() async {
    const permission = Permission.notification;
    // Android only gives a reason to explain after a first no, so one of the
    // two is true if its question was really shown and answered with no.
    final before = await permission.shouldShowRequestRationale;
    await permission.request();
    final wasRefused = before || await permission.shouldShowRequestRationale;
    final status = await ref.read(alertsChannelProvider).status();
    if (!status.notifications && !wasRefused) {
      await openSettings(AlertSettingsPage.notifications);
    }
    ref.invalidateSelf();
  }

  Future<void> openSettings(AlertSettingsPage page) =>
      ref.read(alertsChannelProvider).openSettings(page);
}

/// Shown on Home while something keeps reminders from coming on time.
class AlertProblemCard extends ConsumerWidget {
  const AlertProblemCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(alertStatusProvider).valueOrNull;
    if (status == null || status.isReady) return const SizedBox.shrink();
    final notifier = ref.read(alertStatusProvider.notifier);
    final (title, text, action) = !status.notifications
        ? (
            'Reminders are off',
            'Allow notifications, or AURA cannot remind you of anything.',
            notifier.allowNotifications,
          )
        : !status.background
            ? (
                'Reminders may not come',
                'Android stops AURA in the background. After a restart of the '
                    'phone, even alarms may wait until you open it. Under '
                    'Battery, choose “Unrestricted” or “Optimised”.',
                () => notifier.openSettings(AlertSettingsPage.app),
              )
            : (
                'Reminders may come late',
                'Until you allow the exact time, Android can hold back '
                    'reminders and alarms for up to an hour.',
                () => notifier.openSettings(AlertSettingsPage.exactAlarms),
              );
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: Gaps.m),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gaps.l, Gaps.m, Gaps.s, Gaps.s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(AppIcons.bellOff, color: StatusColors.of(context).warning),
                const SizedBox(width: Gaps.m),
                Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: Gaps.xs),
            Text(text, style: theme.textTheme.bodySmall),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => attempt(context, action),
                child: const Text('Allow'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
