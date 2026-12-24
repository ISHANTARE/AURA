import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/platform/orb_channel.dart';
import '../../../core/security/secret_store.dart';
import '../../../core/settings/app_settings.dart';
import '../../../database/app_database.dart';
import '../../items/data/attachment_store.dart';
import '../../reminders/domain/alert_sync.dart';

/// Removes everything AURA keeps on the phone: items, files, settings and API
/// keys. Stops with an error at the first thing that cannot be removed, so
/// that nobody believes it is gone.
class AppReset {
  AppReset({
    required this.db,
    required this.alerts,
    required this.files,
    required this.settings,
    this.secrets = const SecretStore(),
    this.orb = const OrbChannel(),
  });

  final AppDatabase db;
  final AlertSync alerts;
  final AttachmentStore files;
  final SettingsNotifier settings;
  final SecretStore secrets;
  final OrbChannel orb;

  Future<void> run() async {
    await db.wipeAllData();
    // With an empty database this cancels every alarm and notification.
    await alerts.run();
    await files.deleteAll();
    await _emptyCache();
    await secrets.deleteAll();
    await orb.turnOff();
    await settings.clear();
  }

  Future<void> _emptyCache() async {
    final cache = await getTemporaryDirectory();
    final shared = Directory(p.join(cache.path, 'shared'));
    if (await shared.exists()) await shared.delete(recursive: true);
  }
}
