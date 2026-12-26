import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/alarms/presentation/alarms_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/items/domain/item_time.dart';
import '../../features/items/presentation/item_screen.dart';
import '../../features/items/presentation/new_item_screen.dart';
import '../../features/notes/presentation/notes_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/search/presentation/search_screen.dart';
import '../../features/settings/presentation/ai_screen.dart';
import '../../features/settings/presentation/privacy_policy_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/workspaces/presentation/workspace_screen.dart';
import '../../features/workspaces/presentation/workspaces_screen.dart';
import '../theme/app_icons.dart';
import '../widgets/feedback.dart';
import 'app_shell.dart';
import 'leave_guard.dart';

GoRouter createRouter({required bool onboardingDone}) {
  final root = GlobalKey<NavigatorState>();
  return GoRouter(
    navigatorKey: root,
    initialLocation: onboardingDone ? '/' : '/onboarding',
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(leading: BackButton(onPressed: () => context.go('/'))),
      body: const Notice(
          icon: AppIcons.nothingFound, title: 'There is nothing here'),
    ),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell),
        branches: [
          for (final (path, screen) in const [
            ('/', HomeScreen()),
            ('/alarms', AlarmsScreen()),
            ('/workspaces', WorkspacesScreen()),
            ('/notes', NotesScreen()),
          ])
            StatefulShellBranch(routes: [
              GoRoute(path: path, builder: (_, __) => screen),
            ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/settings',
              builder: (_, __) => const SettingsScreen(),
              routes: [
                // These cover the bar at the bottom.
                GoRoute(
                    path: 'ai',
                    parentNavigatorKey: root,
                    builder: (_, __) => const AiScreen()),
                GoRoute(
                    path: 'privacy',
                    parentNavigatorKey: root,
                    builder: (_, __) => const PrivacyPolicyScreen()),
              ],
            ),
          ]),
        ],
      ),
      GoRoute(
        path: '/item/:id',
        builder: (_, state) =>
            ItemScreen(state.pathParameters['id']!, key: state.pageKey),
      ),
      GoRoute(
        path: '/new',
        builder: (_, state) {
          final query = state.uri.queryParameters;
          return NewItemScreen(
            type: ItemType.values
                    .where((t) => t.name == query['type'])
                    .firstOrNull ??
                ItemType.task,
            day: DateTime.tryParse(query['day'] ?? ''),
            workspaceId: query['workspace'],
          );
        },
      ),
      GoRoute(
        path: '/workspace/:id',
        builder: (_, state) => WorkspaceScreen(state.pathParameters['id']!),
      ),
      GoRoute(path: '/search', builder: (_, __) => const SearchScreen()),
      GoRoute(
          path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
    ],
  );
}

/// Opens a screen that a notification, the tile or the floating button asked
/// for. What is not saved yet is not thrown away without a question.
Future<void> openRoute(GoRouter router, String route) async {
  const tabs = {'/', '/alarms', '/workspaces', '/notes', '/settings'};
  final isPage = RegExp(r'^/item/[\w-]+$').hasMatch(route);
  if (!isPage && !tabs.contains(route)) return;
  // A new page lies on top of the others, but a tab closes them.
  if (!await (isPage
      ? LeaveGuard.mayLeaveSheets()
      : LeaveGuard.mayLeaveAll())) {
    return;
  }
  // A calendar, a menu or a sheet belongs to the page below it. Left open, it
  // would close the new page in its place.
  router.routerDelegate.navigatorKey.currentState
      ?.popUntil((r) => r is PageRoute);
  if (!isPage) {
    router.go(route);
  } else if (router.state.uri.path != route) {
    unawaited(router.push(route));
  }
}
