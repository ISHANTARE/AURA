import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/navigation/router.dart';
import 'core/providers.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';
import 'core/time/time_text.dart';
import 'core/widgets/feedback.dart';
import 'features/capture/presentation/capture_controller.dart';
import 'features/capture/presentation/capture_sheet.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/items/data/attachment_store.dart';
import 'features/reminders/data/alerts_channel.dart';
import 'features/reminders/domain/alert_sync.dart';

/// The app itself. The capture sheet and the share sheet over other apps are
/// `SheetApp`.
class AuraApp extends ConsumerStatefulWidget {
  const AuraApp({super.key});

  @override
  ConsumerState<AuraApp> createState() => _AuraAppState();
}

class _AuraAppState extends ConsumerState<AuraApp> with WidgetsBindingObserver {
  static const _navigation = MethodChannel('aura/navigation');

  late final GoRouter _router =
      createRouter(onboardingDone: ref.read(settingsProvider).onboardingDone);
  StreamSubscription<void>? _connection;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AlertsChannel.channel.setMethodCallHandler((call) async {
      if (call.method == 'sync') await _catchUp();
    });
    _navigation.setMethodCallHandler((call) async {
      // Android gets its answer at once. The user may have to give one first.
      if (call.method == 'routeWaiting') unawaited(_quietly(_openWaitingRoute));
    });
    _connection = ref
        .read(connectionProvider)
        .restored
        .listen((_) => _quietly(_sortWaiting));
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AlertsChannel.channel.setMethodCallHandler(null);
    _navigation.setMethodCallHandler(null);
    _connection?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_catchUp());
  }

  Future<void> _start() async {
    await _quietly(_openWaitingRoute);
    await _catchUp();
    await _quietly(ref.read(itemServiceProvider).purgeDeleted);
    await _quietly(AttachmentStore(ref.read(databaseProvider)).removeLeftovers);
  }

  /// Brings in what happened while the app was not looking: buttons on
  /// notifications, captures from other apps, a journey to another time zone.
  Future<void> _catchUp() async {
    final alerts = ref.read(alertSyncProvider);
    await _quietly(() => ref.read(prefsProvider).setBool(AlertSync.key24Hour,
        WidgetsBinding.instance.platformDispatcher.alwaysUse24HourFormat));
    await _quietly(() => alerts.applyActions(ref.read(itemServiceProvider)));
    ref.read(databaseProvider).refreshFromDisk();
    await _quietly(alerts.followTimeZone);
    await _quietly(alerts.run);
    await _quietly(_sortWaiting);
  }

  /// Reads the captures that waited for a connection, and says what was saved.
  Future<void> _sortWaiting() async {
    final saved = await ref.read(waitingCapturesProvider).run();
    final context = _router.routerDelegate.navigatorKey.currentContext;
    if (saved.isEmpty || context == null || !context.mounted) return;
    showDone(
      context,
      saved.length == 1
          ? savedMessage(context, saved.single)
          : '${saved.length} captures that waited are saved',
      undo: () async {
        for (final each in saved) {
          await each.undo?.call();
        }
      },
    );
  }

  Future<void> _openWaitingRoute() async {
    final route = await _navigation.invokeMethod<String>('takeRoute');
    if (route != null && ref.read(settingsProvider).onboardingDone) {
      // The morning summary is about today.
      if (route == '/') ref.read(chosenDayProvider.notifier).state = null;
      await openRoute(_router, route);
    }
  }

  /// One step that fails must not stop the others.
  Future<void> _quietly(Future<Object?> Function() step) async {
    try {
      await step();
    } catch (e, stack) {
      FlutterError.reportError(FlutterErrorDetails(
          exception: e, stack: stack, library: 'AURA start-up'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp.router(
      title: 'AURA',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.of(settings.accent, Brightness.light),
      darkTheme: AppTheme.of(settings.accent, Brightness.dark),
      themeMode: settings.themeMode,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: appLocales,
      routerConfig: _router,
    );
  }
}
