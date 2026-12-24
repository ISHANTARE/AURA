import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Lets the user pick one of [options]. Returns null if they go back, so a
/// value of null has to be wrapped by the caller.
Future<T?> chooseOne<T extends Object>(
  BuildContext context, {
  required String title,
  required Map<T, String> options,
  required T? current,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gaps.l, 0, Gaps.l, Gaps.s),
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: Gaps.l),
              children: [
                for (final MapEntry(:key, :value) in options.entries)
                  ListTile(
                    title: Text(value),
                    selected: key == current,
                    trailing: key == current ? const Icon(Icons.check) : null,
                    onTap: () => Navigator.pop(context, key),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
