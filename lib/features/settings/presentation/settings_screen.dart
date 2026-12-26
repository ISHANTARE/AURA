import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/config/ai_providers.dart';
import '../../../core/config/ai_settings.dart';
import '../../../core/platform/files_channel.dart';
import '../../../core/platform/orb_channel.dart';
import '../../../core/providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/accent.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/version.dart';
import '../../../core/widgets/choice_sheet.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../core/widgets/text_dialog.dart';
import '../../capture/domain/capture_consent.dart';
import '../../items/data/attachment_store.dart';
import '../../items/presentation/item_look.dart';
import '../../reminders/data/alerts_channel.dart';
import '../../reminders/presentation/alert_status.dart';
import '../domain/app_reset.dart';
import '../domain/backup.dart';

final orbProvider = Provider((ref) => const OrbChannel());

const _languages = {
  '': 'Language of the phone',
  'en-IN': 'English (India)',
  'en-GB': 'English (UK)',
  'en-US': 'English (US)',
  'hi-IN': 'Hindi',
  'ar-SA': 'Arabic',
  'zh-CN': 'Chinese (Mandarin)',
  'fr-FR': 'French',
  'de-DE': 'German',
  'ja-JP': 'Japanese',
  'ko-KR': 'Korean',
  'pt-BR': 'Portuguese (Brazil)',
  'es-ES': 'Spanish',
};

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(titleSpacing: Gaps.l, title: const Caps('Settings')),
        body: const PageList(children: [
          _You(),
          _Reminders(),
          _Voice(),
          _Orb(),
          _Data(),
          _About(),
        ]),
      );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [SectionTitle(title), CardGroup(children: children)],
      );
}

/// Settings stay in memory like every tab. What can be changed elsewhere is
/// read again whenever they come to the front.
mixin _LoadsWhenShown<T extends StatefulWidget> on State<T> {
  bool _isShown = false;

  Future<void> _load();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // It is off for hidden tabs and for pages below another one.
    final isShown = TickerMode.of(context);
    if (isShown && !_isShown) unawaited(_load());
    _isShown = isShown;
  }
}

class _You extends ConsumerWidget {
  const _You();

  Future<void> _editName(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(settingsProvider.notifier);
    final name = await askForText(context,
        title: 'Your name',
        current: ref.read(settingsProvider).userName,
        maxLength: 40,
        capitalization: TextCapitalization.words);
    if (name != null) await settings.setUserName(name);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final initial = settings.userName.trim().characters.firstOrNull;
    return _Section('You', [
      ListTile(
        leading: ExcludeSemantics(
          child: CircleAvatar(
            radius: 22,
            backgroundColor: colors.primary,
            foregroundColor: colors.onPrimary,
            child: initial == null
                ? const Icon(AppIcons.person, size: 22)
                : MediaQuery.withNoTextScaling(
                    child: Text(initial.toUpperCase(),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: colors.onPrimary))),
          ),
        ),
        title: const Text('Name'),
        subtitle: Text(settings.userName.isEmpty
            ? 'For the greeting on Home'
            : settings.userName),
        trailing: const Icon(AppIcons.edit, size: 20),
        onTap: () => _editName(context, ref),
      ),
      ListTile(
        title: const Text('Appearance'),
        subtitle: Text(_modes[settings.themeMode]!),
        trailing: const Icon(AppIcons.choose),
        onTap: () async {
          final mode = await chooseOne(context,
              title: 'Appearance',
              options: _modes,
              current: settings.themeMode);
          if (mode != null) await notifier.setThemeMode(mode);
        },
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Gaps.l, Gaps.m, Gaps.s, Gaps.s),
        child: SpreadLine(
          start: Text('Colour', style: Theme.of(context).textTheme.bodyLarge),
          end: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final accent in Accent.values)
                Semantics(
                  button: true,
                  selected: accent == settings.accent,
                  label: accent.label,
                  child: InkResponse(
                    radius: 24,
                    onTap: () async {
                      await notifier.setAccent(accent);
                      await ref.read(orbProvider).setColor(accent.onDark);
                    },
                    child: SizedBox.square(
                      dimension: 48,
                      child: Center(
                        child: CircleAvatar(
                          radius: 13,
                          backgroundColor:
                              isDark ? accent.onDark : accent.onLight,
                          child: accent == settings.accent
                              ? Icon(AppIcons.check,
                                  size: 18,
                                  color:
                                      Theme.of(context).colorScheme.onPrimary)
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ]);
  }

  static const _modes = {
    ThemeMode.dark: 'Dark',
    ThemeMode.light: 'Light',
    ThemeMode.system: 'Same as the phone',
  };
}

class _Reminders extends ConsumerWidget {
  const _Reminders();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final sync = ref.read(alertSyncProvider).run;
    final status = ref.watch(alertStatusProvider).valueOrNull;
    final alerts = ref.read(alertStatusProvider.notifier);
    final text = context.timeText;
    String hour(int h) => text.time(DateTime(2026, 1, 1, h));

    Widget problem(String title, String text, Future<void> Function() fix) =>
        ListTile(
          leading:
              Icon(AppIcons.problem, color: StatusColors.of(context).warning),
          title: Text(title),
          subtitle: Text(text),
          trailing: TextButton(
              onPressed: () => attempt(context, fix),
              child: const Text('Allow')),
        );

    return _Section('Reminders', [
      if (status != null && !status.notifications)
        problem('Notifications are off', 'AURA cannot remind you of anything.',
            alerts.allowNotifications),
      if (status != null && !status.background)
        problem(
            'Android stops AURA in the background',
            'Reminders come only while AURA is open. After a restart of the '
                'phone, alarms may not ring either until you open it. Under '
                'Battery, choose “Unrestricted” or “Optimised”.',
            () => alerts.openSettings(AlertSettingsPage.app)),
      if (status != null && !status.exactAlarms)
        problem(
            'Exact time is not allowed',
            'Reminders and alarms can come up to an hour late.',
            () => alerts.openSettings(AlertSettingsPage.exactAlarms)),
      if (status != null && !status.fullScreen)
        problem(
            'Alarms cannot open the screen',
            'They ring, but only show a notification.',
            () => alerts.openSettings(AlertSettingsPage.fullScreen)),
      if (status != null && status.background && !status.unrestrictedBattery)
        problem(
            'Battery saving is on',
            'Some phones hold back apps that you do not open for days. '
                'Choose “Unrestricted” for AURA.',
            () => alerts.openSettings(AlertSettingsPage.battery)),
      ListTile(
        title: const Text('Remind me'),
        subtitle: Text('${reminderLabel(settings.defaultReminder)}, '
            'unless I say something else'),
        trailing: const Icon(AppIcons.choose),
        onTap: () async {
          final minutes = await chooseOne(context,
              title: 'Remind me',
              current: settings.defaultReminder,
              options: {
                for (final m in const [0, 5, 10, 15, 30, 60, 24 * 60])
                  m: reminderLabel(m),
              });
          if (minutes != null) await notifier.setDefaultReminder(minutes);
        },
      ),
      SwitchListTile(
        title: const Text('Morning summary'),
        subtitle: const Text('What the day holds, if there is anything'),
        value: settings.briefing,
        onChanged: (on) async {
          await notifier.setBriefing(on);
          await sync();
        },
      ),
      if (settings.briefing)
        ListTile(
          title: const Text('Time of the summary'),
          subtitle: Text(hour(settings.briefingHour)),
          trailing: const Icon(AppIcons.choose),
          onTap: () async {
            final h = await chooseOne(context,
                title: 'Time of the summary',
                current: settings.briefingHour,
                options: {for (var h = 4; h <= 12; h++) h: hour(h)});
            if (h == null) return;
            await notifier.setBriefingHour(h);
            await sync();
          },
        ),
      SwitchListTile(
        title: const Text('Forgotten tasks'),
        subtitle: const Text('Mention important tasks that still have no date'),
        value: settings.nudges,
        onChanged: (on) async {
          await notifier.setNudges(on);
          await sync();
        },
      ),
      ListTile(
        title: const Text('Sound of reminders'),
        subtitle: const Text('In the settings of the phone'),
        trailing: const Icon(AppIcons.openOutside, size: 20),
        onTap: () => attempt(context,
            () => alerts.openSettings(AlertSettingsPage.reminderSound)),
      ),
    ]);
  }
}

class _Voice extends ConsumerStatefulWidget {
  const _Voice();

  @override
  ConsumerState<_Voice> createState() => _VoiceState();
}

class _VoiceState extends ConsumerState<_Voice> with _LoadsWhenShown {
  bool _consent = false;
  String _service = '';

  @override
  Future<void> _load() async {
    final consent = await CaptureConsent.isGiven();
    final ai = await AiSettings.load();
    if (!mounted) return;
    setState(() {
      _consent = consent;
      _service = ai.canCall
          ? '${AiProvider.byId(ai.providerId)?.label ?? 'Another service'}'
              ', ${ai.model}'
          : 'Not set up. AURA reads simple sentences by itself';
    });
  }

  Future<void> _setConsent(bool on) async {
    if (on) {
      final agreed = await confirm(context,
          title: 'Process your words?',
          text: CaptureConsent.disclosure,
          action: 'Agree');
      if (!agreed) return;
    }
    await CaptureConsent.set(on);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(settingsProvider).voiceLocale ?? '';
    return _Section('Voice and AI', [
      SwitchListTile(
        title: const Text('Process my words'),
        subtitle: const Text(
            'Lets the speech service, and your AI service if you have one, '
            'handle your words'),
        value: _consent,
        onChanged: _setConsent,
      ),
      ListTile(
        title: const Text('Spoken language'),
        subtitle: Text(_languages[locale] ?? locale),
        trailing: const Icon(AppIcons.choose),
        onTap: () async {
          final tag = await chooseOne(context,
              title: 'Spoken language', options: _languages, current: locale);
          if (tag == null) return;
          await ref
              .read(settingsProvider.notifier)
              .setVoiceLocale(tag.isEmpty ? null : tag);
        },
      ),
      ListTile(
        title: const Text('AI service'),
        subtitle: Text(_service),
        trailing: const Icon(AppIcons.next),
        onTap: () => context.push('/settings/ai'),
      ),
    ]);
  }
}

class _Orb extends ConsumerStatefulWidget {
  const _Orb();

  @override
  ConsumerState<_Orb> createState() => _OrbState();
}

class _OrbState extends ConsumerState<_Orb> with _LoadsWhenShown {
  late final AppLifecycleListener _lifecycle;
  bool _isOn = false;

  /// The user is in Android's settings to allow it.
  bool _isWaiting = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _resumed);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Future<void> _load() async {
    final orb = ref.read(orbProvider);
    final isOn = await orb.isOn() && await orb.isAllowed();
    if (mounted) setState(() => _isOn = isOn);
  }

  Future<void> _resumed() async {
    if (_isWaiting) {
      _isWaiting = false;
      if (await ref.read(orbProvider).isAllowed()) return _set(true);
    }
    await _load();
  }

  Future<void> _set(bool on) async {
    final orb = ref.read(orbProvider);
    if (!on) {
      await orb.turnOff();
    } else if (!await orb.isAllowed()) {
      if (!mounted) return;
      final open = await confirm(context,
          title: 'Show over other apps?',
          text: 'Android has to allow this first. Find AURA in the list that '
              'opens and switch it on.',
          action: 'Open settings');
      if (!open) return;
      _isWaiting = true;
      await orb.openPermission();
      return;
    } else {
      final isOn = await orb.turnOn(ref.read(settingsProvider).accent.onDark);
      await _load();
      if (!isOn) throw StateError('Android did not start the floating button');
      return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) => _Section('Capture from anywhere', [
        SwitchListTile(
          title: const Text('Floating button'),
          subtitle: const Text(
              'Speak to AURA from any app. Drag it where you want it'),
          value: _isOn,
          onChanged: (on) => attempt(context, () => _set(on)),
        ),
      ]);
}

class _Data extends ConsumerStatefulWidget {
  const _Data();

  @override
  ConsumerState<_Data> createState() => _DataState();
}

class _DataState extends ConsumerState<_Data> {
  bool _isBusy = false;

  Future<void> _run(Future<String?> Function() action) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    final message = await attempt(context, action);
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (message != null) showDone(context, message);
  }

  Future<String?> _export() async {
    final text = await Backup(ref.read(databaseProvider)).export();
    final day = DateFormat('yyyy-MM-dd').format(DateTime.now());
    return await FilesChannel.saveText('AURA $day.json', text)
        ? 'Backup saved'
        : null;
  }

  Future<String?> _import() async {
    final text = await FilesChannel.openText();
    if (text == null) return null;
    try {
      final count = await Backup(ref.read(databaseProvider)).import(text);
      await ref.read(alertSyncProvider).run();
      return switch (count) {
        0 => 'Everything in this backup is here already',
        1 => 'One item imported',
        _ => '$count items imported',
      };
    } on BackupException catch (e) {
      return e.message;
    }
  }

  Future<void> _reset() async {
    final sure = await confirm(context,
        title: 'Delete everything?',
        text: 'All items, workspaces, files, settings and keys on this phone '
            'will be gone. This cannot be undone. Export a backup first if you '
            'may need them.',
        action: 'Delete everything',
        isDangerous: true);
    if (!sure || !mounted) return;
    final db = ref.read(databaseProvider);
    // A notification may lead away from this page meanwhile.
    final router = GoRouter.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    var isCovered = true;
    unawaited(showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const _Deleting()).whenComplete(() {
      isCovered = false;
    }));
    final done = await attempt(context, () async {
      await AppReset(
        db: db,
        alerts: ref.read(alertSyncProvider),
        files: AttachmentStore(db),
        settings: ref.read(settingsProvider.notifier),
      ).run();
      return true;
    });
    if (done == true) {
      router.go('/onboarding');
    } else if (isCovered) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) => _Section('Your data', [
        ListTile(
          title: const Text('Export a backup'),
          subtitle: const Text('Items and workspaces as one file, without '
              'shared files, settings and keys'),
          trailing: _isBusy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : null,
          onTap: () => _run(_export),
        ),
        ListTile(
          title: const Text('Import a backup'),
          subtitle: const Text('Adds it to what is here'),
          onTap: () => _run(_import),
        ),
        ListTile(
          title: Text('Delete everything',
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
          onTap: _reset,
        ),
      ]);
}

/// Covers the app until everything is gone. It cannot be closed.
class _Deleting extends StatelessWidget {
  const _Deleting();

  @override
  Widget build(BuildContext context) => const PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Deleting everything'),
          content: LinearProgressIndicator(),
        ),
      );
}

class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) => _Section('About', [
        ListTile(
          title: const Text('Privacy policy'),
          trailing: const Icon(AppIcons.next),
          onTap: () => context.push('/settings/privacy'),
        ),
        ListTile(
          title: const Text('Open-source licences'),
          trailing: const Icon(AppIcons.next),
          onTap: () => showLicensePage(
              context: context,
              applicationName: 'AURA',
              applicationVersion: appVersion),
        ),
        const ListTile(title: Text('Version'), trailing: Text(appVersion)),
      ]);
}
