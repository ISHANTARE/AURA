import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';

/// Shows PRIVACY_POLICY.md, which is part of the app, so that it can be read
/// offline and always matches the installed version.
class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
  final Future<String> _text =
      rootBundle.loadString('PRIVACY_POLICY.md', cache: false);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Caps('Privacy policy')),
        body: FutureBuilder(
          future: _text,
          builder: (context, snapshot) => snapshot.hasError
              ? const Notice(
                  icon: AppIcons.late, title: 'The policy could not be opened')
              : PageList(children: [
                  for (final line in (snapshot.data ?? '')
                      .replaceAll(_tableHead, '')
                      .split('\n'))
                    if (_block(context, line.trim()) case final block?) block,
                ]),
        ),
      );

  /// Each row reads well without the names of the columns.
  static final RegExp _tableHead = RegExp(r'^\|.*\n\|---.*$', multiLine: true);

  /// Covers just the Markdown that the policy uses.
  static Widget? _block(BuildContext context, String line) {
    if (line.isEmpty) return null;
    final styles = Theme.of(context).textTheme;
    if (line.startsWith('#')) {
      return Padding(
        padding: const EdgeInsets.only(top: Gaps.xl, bottom: Gaps.xs),
        child: Semantics(
          header: true,
          child: Text(line.replaceFirst(RegExp(r'^#+ '), ''),
              style: styles.titleMedium),
        ),
      );
    }
    var text = line
        .replaceAll('**', '')
        .replaceAllMapped(RegExp(r'\[(.+?)\]\(.+?\)'), (m) => m[1]!);
    if (text.startsWith('- ')) text = '•  ${text.substring(2)}';
    if (text.startsWith('|')) {
      text = text
          .split('|')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .join(': ');
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gaps.xs),
      child: Text(text, style: styles.bodyMedium),
    );
  }
}
