import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/capture/presentation/capture_sheet.dart';
import '../../features/workspaces/presentation/workspace_editor.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../widgets/orb.dart';
import 'pill_bar.dart';

/// The five main pages, with the bar that leads to them.
class AppShell extends StatelessWidget {
  const AppShell(this.shell, {super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) => PopScope(
        // Back leads to Home before it leaves the app.
        canPop: shell.currentIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) shell.goBranch(0);
        },
        child: Scaffold(
          body: shell,
          // Home has a card to speak, and its button to add is at the top.
          floatingActionButton: switch (shell.currentIndex) {
            1 => _Buttons(
                add: 'New alarm',
                onAdd: () => context.push('/new?type=alarm'),
              ),
            2 => _Buttons(
                add: 'New workspace',
                onAdd: () => addWorkspace(context),
              ),
            3 => _Buttons(
                add: 'New note',
                onAdd: () => context.push('/new?type=note'),
              ),
            _ => null,
          },
          bottomNavigationBar: PillBar(
            selected: shell.currentIndex,
            onSelected: (index) => shell.goBranch(index,
                initialLocation: index == shell.currentIndex),
            tabs: const [
              (AppIcons.home, 'Home'),
              (AppIcons.alarm, 'Alarms'),
              (AppIcons.workspaces, 'Workspaces'),
              (AppIcons.note, 'Notes'),
              (AppIcons.settings, 'Settings'),
            ],
          ),
        ),
      );
}

/// Speak, or add something by hand.
class _Buttons extends StatelessWidget {
  const _Buttons({required this.add, required this.onAdd});

  final String add;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton(
            heroTag: null,
            tooltip: 'Tell AURA',
            elevation: 0,
            highlightElevation: 0,
            backgroundColor: Colors.transparent,
            shape: const CircleBorder(),
            onPressed: () => showCaptureSheet(context),
            child: Semantics(
              label: 'Tell AURA',
              child: const ExcludeSemantics(child: Orb(isRing: true)),
            ),
          ),
          const SizedBox(height: Gaps.m),
          FloatingActionButton(
            heroTag: null,
            tooltip: add,
            onPressed: onAdd,
            child: Icon(AppIcons.add, semanticLabel: add),
          ),
        ],
      );
}
