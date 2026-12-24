import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';

/// Shows PRIVACY_POLICY.md, which is bundled with the app so that it can be
/// read offline and always matches the installed version.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const PrivacyPolicyScreen()));

  static Future<String> _load() =>
      rootBundle.loadString('PRIVACY_POLICY.md', cache: false);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuraColors.bgOf(context),
      appBar: AppBar(
        backgroundColor: AuraColors.bgOf(context),
        title: const Text('Privacy policy'),
      ),
      body: FutureBuilder<String>(
        future: _load(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('The policy could not be opened.'));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              for (final line in (snapshot.data ?? '').split('\n'))
                if (_block(context, line.trim()) case final block?) block,
            ],
          );
        },
      ),
    );
  }

  /// Covers just the Markdown that the policy uses.
  static Widget? _block(BuildContext context, String line) {
    if (line.isEmpty || line.startsWith('|---')) return null;

    final color = AuraColors.textPrimaryOf(context);
    if (line.startsWith('#')) {
      return Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Semantics(
          header: true,
          child: Text(
            line.replaceFirst(RegExp(r'^#+ '), ''),
            style: AuraTypography.cardTitle.copyWith(color: color),
          ),
        ),
      );
    }

    var text = line
        .replaceAll('**', '')
        .replaceAllMapped(RegExp(r'\[(.+?)\]\(.+?\)'), (m) => m[1]!);
    if (text.startsWith('- ')) text = '•  ${text.substring(2)}';
    if (text.startsWith('|')) {
      text = text.split('|').map((c) => c.trim()).where((c) => c.isNotEmpty).join(': ');
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(text,
          style: AuraTypography.bodyPrimary.copyWith(color: color)),
    );
  }
}
