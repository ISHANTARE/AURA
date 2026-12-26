import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../core/widgets/orb.dart';
import '../../capture/domain/capture_consent.dart';
import '../../capture/presentation/capture_controller.dart';
import '../../reminders/data/alerts_channel.dart';
import '../../reminders/presentation/alert_status.dart';

/// Three pages at the first start. Everything on them can be skipped and
/// changed later.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final _name =
      TextEditingController(text: ref.read(settingsProvider).userName);
  int _page = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next() {
    FocusScope.of(context).unfocus();
    setState(() => _page++);
  }

  Future<void> _finish() async {
    final settings = ref.read(settingsProvider.notifier);
    await settings.setUserName(_name.text);
    await settings.finishOnboarding();
    if (mounted) context.go('/');
  }

  Future<void> _agree() async {
    await CaptureConsent.set(true);
    // Right after the explanation, as Google Play wants it. A no is fine: the
    // capture sheet says how to go on.
    await ref.read(microphoneProvider)();
    await _finish();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _page == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _page--);
        },
        child: Scaffold(
          body: SafeArea(
            child: PageWidth(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: KeyedSubtree(
                  key: ValueKey(_page),
                  child: switch (_page) {
                    0 => _welcome(),
                    1 => _reminders(),
                    _ => _voice(),
                  },
                ),
              ),
            ),
          ),
        ),
      );

  Widget _welcome() => _Page(
        step: 1,
        title: 'Say it, and AURA remembers',
        actions: [
          FilledButton(onPressed: _next, child: const Text('Continue')),
        ],
        children: [
          const _Example(AppIcons.task, '“Call the dentist tomorrow at 10”'),
          const _Example(AppIcons.alarm, '“Wake me up at 7 every weekday”'),
          const _Example(AppIcons.note, '“Note that the parking code is 4821”'),
          const SizedBox(height: Gaps.xl),
          Named('Your name',
              child: TextField(
                controller: _name,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                    hintText: 'Your name, if you like', counterText: ''),
              )),
        ],
      );

  Widget _reminders() {
    final status = ref.watch(alertStatusProvider).valueOrNull;
    final alerts = ref.read(alertStatusProvider.notifier);
    final isReady =
        status == null || status.notifications && status.exactAlarms;
    return _Page(
      step: 2,
      icon: AppIcons.bell,
      title: 'Reminders on time',
      text: 'AURA reminds you at the minute you choose, and alarms ring until '
          'you stop them. For that, Android has to allow it.',
      actions: [
        FilledButton(
          onPressed: _next,
          child: Text(isReady ? 'Continue' : 'Continue without'),
        ),
      ],
      children: [
        if (status != null)
          CardGroup(children: [
            _Permission(
              title: 'Notifications',
              isAllowed: status.notifications,
              onAllow: () => attempt(context, alerts.allowNotifications),
            ),
            _Permission(
              title: 'Exact time',
              isAllowed: status.exactAlarms,
              onAllow: () => attempt(context,
                  () => alerts.openSettings(AlertSettingsPage.exactAlarms)),
            ),
          ]),
      ],
    );
  }

  Widget _voice() => _Page(
        step: 3,
        icon: AppIcons.privacy,
        title: 'Your voice and your words',
        text: CaptureConsent.disclosure,
        actions: [
          FilledButton(onPressed: _agree, child: const Text('Agree and start')),
          TextButton(onPressed: _finish, child: const Text('Not now')),
        ],
      );
}

class _Page extends StatelessWidget {
  const _Page({
    required this.step,
    this.icon,
    required this.title,
    this.text,
    this.children = const [],
    required this.actions,
  });

  final int step;

  /// The orb if there is none.
  final IconData? icon;
  final String title;
  final String? text;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding:
                const EdgeInsets.fromLTRB(Gaps.xl, Gaps.xxl, Gaps.xl, Gaps.xl),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: switch (icon) {
                  null => const ExcludeSemantics(child: Orb(size: 72)),
                  final icon => TintedIcon(icon,
                      color: theme.colorScheme.primary, size: 72),
                },
              ),
              const SizedBox(height: Gaps.xl),
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.headlineMedium),
              ),
              const SizedBox(height: Gaps.m),
              if (text case final text?) ...[
                Text(text,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: Gaps.xl),
              ],
              ...children,
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Gaps.xl, 0, Gaps.xl, Gaps.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('$step of 3',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall),
              const SizedBox(height: Gaps.m),
              ...actions,
            ],
          ),
        ),
      ],
    );
  }
}

class _Example extends StatelessWidget {
  const _Example(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Gaps.s),
        child: Row(
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: Gaps.m),
            Expanded(
                child:
                    Text(text, style: Theme.of(context).textTheme.bodyLarge)),
          ],
        ),
      );
}

class _Permission extends StatelessWidget {
  const _Permission({
    required this.title,
    required this.isAllowed,
    required this.onAllow,
  });

  final String title;
  final bool isAllowed;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(title),
        subtitle: Text(isAllowed ? 'Allowed' : 'Not allowed yet'),
        trailing: isAllowed
            ? Icon(AppIcons.done, color: StatusColors.of(context).success)
            : TextButton(onPressed: onAllow, child: const Text('Allow')),
      );
}
