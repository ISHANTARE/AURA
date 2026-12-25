import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/capture/presentation/capture_sheet.dart';

/// The four main pages, with the microphone in reach on each of them.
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
          floatingActionButton: FloatingActionButton(
            tooltip: 'Tell AURA',
            shape: const CircleBorder(),
            onPressed: () => showCaptureSheet(context),
            child: const Icon(Icons.mic_none, semanticLabel: 'Tell AURA'),
          ),
          bottomNavigationBar: MediaQuery.withClampedTextScaling(
            // A quarter of a narrow screen is not wide enough for larger names.
            maxScaleFactor:
                (MediaQuery.sizeOf(context).width / 320).clamp(1, 1.3),
            child: NavigationBar(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: (index) => shell.goBranch(index,
                  initialLocation: index == shell.currentIndex),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Home',
                ),
                NavigationDestination(icon: Icon(Icons.alarm), label: 'Alarms'),
                NavigationDestination(
                  icon: Icon(Icons.folder_outlined),
                  selectedIcon: Icon(Icons.folder),
                  label: 'Workspaces',
                ),
                NavigationDestination(icon: Icon(Icons.notes), label: 'Notes'),
              ],
            ),
          ),
        ),
      );
}
