import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_theme.dart';
import 'feedback.dart';

/// Shows a live value. While it loads for the first time there is nothing to
/// see, and later changes keep the old content until the new one is there.
class Live<T> extends StatelessWidget {
  const Live(this.value, {super.key, required this.builder});

  final AsyncValue<T> value;
  final Widget Function(T value) builder;

  @override
  Widget build(BuildContext context) => switch (value) {
        // Has to come first: reading the value of an error throws it.
        AsyncValue(hasError: true, hasValue: false) => const Notice(
            icon: Icons.error_outline,
            title: 'This could not be loaded',
            text: 'Close AURA and open it again. Your data is still there.',
          ),
        AsyncValue(:final value?) => builder(value),
        _ => const SizedBox.shrink(),
      };
}

/// Opens a sheet from the bottom, above the tabs and the microphone, and clear
/// of Android's own buttons.
///
/// A swipe closes it without asking a [PopScope]. So a sheet that [holdsWork]
/// has a button to close it instead.
Future<T?> showSheet<T>(
  BuildContext context, {
  bool holdsWork = false,
  required WidgetBuilder builder,
}) =>
    showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: !holdsWork,
      showDragHandle: !holdsWork,
      builder: (context) => SafeArea(
        top: false,
        child: holdsWork
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SheetCloseButton(),
                  Flexible(child: Builder(builder: builder)),
                ],
              )
            : Builder(builder: builder),
      ),
    );

/// A button with only an icon. Its [name] appears on a long press, and a screen
/// reader says it. Android needs it in both places.
class IconAction extends StatelessWidget {
  const IconAction(
    this.name,
    this.icon, {
    super.key,
    this.size,
    required this.onPressed,
  });

  final String name;
  final IconData icon;
  final double? size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: name,
        icon: Icon(icon, size: size, semanticLabel: name),
        onPressed: onPressed,
      );
}

/// Closes a sheet, unless something in it wants to ask first.
class SheetCloseButton extends StatelessWidget {
  const SheetCloseButton({super.key});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(top: Gaps.xs, right: Gaps.xs),
          child: IconAction(
            'Close',
            Icons.close,
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
      );
}

/// A button that opens a list of things to do. Back closes the list only.
class ActionMenu extends StatelessWidget {
  const ActionMenu({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.actions,
  });

  final String tooltip;
  final IconData icon;
  final List<(IconData, String, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
        tooltip: tooltip,
        icon: Icon(icon, semanticLabel: tooltip),
        position: PopupMenuPosition.under,
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          for (final (icon, label, action) in actions)
            PopupMenuItem(
              value: action,
              child: Row(children: [
                Icon(icon),
                const SizedBox(width: Gaps.m),
                Flexible(child: Text(label)),
              ]),
            ),
        ],
      );
}

/// The heading of a group in a list.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Gaps.xs, Gaps.xl, 0, Gaps.s),
        child: SpreadLine(
          start: Semantics(
            header: true,
            child: Text(text, style: Theme.of(context).textTheme.labelMedium),
          ),
          end: trailing,
        ),
      );
}

/// Two things at the ends of a line, or below each other if large text needs
/// the space.
class SpreadLine extends StatelessWidget {
  const SpreadLine({super.key, required this.start, this.end});

  final Widget start;
  final Widget? end;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Gaps.l,
          children: [start, if (end case final end?) end],
        ),
      );
}

/// Rows that belong together, on one card with lines between them.
class CardGroup extends StatelessWidget {
  const CardGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        child: Column(
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const Divider(indent: Gaps.l, endIndent: Gaps.l),
              child,
            ],
          ],
        ),
      );
}

/// Keeps lines readable on tablets and in landscape.
class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: child,
        ),
      );
}

/// A scrolling page of cards.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children, this.bottom = Gaps.xxl});

  final List<Widget> children;
  final double bottom;

  @override
  Widget build(BuildContext context) => PageWidth(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
              Gaps.l, 0, Gaps.l, bottom + MediaQuery.paddingOf(context).bottom),
          children: children,
        ),
      );
}
