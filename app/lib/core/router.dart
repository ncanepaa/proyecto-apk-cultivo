import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/login_page.dart';
import '../features/assistant/assistant_page.dart';
import '../features/calendar/calendar_page.dart';
import '../features/home/home_page.dart';
import '../features/notifications/notifications_page.dart';
import '../features/plants/plant_detail_page.dart';
import '../features/plants/plant_form_page.dart';
import '../features/plants/plants_page.dart';
import '../features/shell/app_shell.dart';
import '../features/postharvest/postharvest_page.dart';
import '../features/profile/profile_page.dart';
import '../features/profile/products_page.dart';
import '../features/profile/workspace_management_page.dart';
import '../features/stats/stats_page.dart';
import '../features/weather/location_page.dart';

class _AuthRefresh extends ChangeNotifier {
  late final StreamSubscription _sub;
  _AuthRefresh() { _sub = Supabase.instance.client.auth.onAuthStateChange.listen((_) => notifyListeners()); }
  @override
  void dispose() { _sub.cancel(); super.dispose(); }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh();
  ref.onDispose(refresh.dispose);
  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final logged = Supabase.instance.client.auth.currentSession != null;
      final atLogin = state.matchedLocation == '/login';
      if (!logged) return atLogin ? null : '/login';
      if (atLogin) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/', builder: (_, __) => const HomePage())]),
          StatefulShellBranch(routes: [GoRoute(path: '/plants', builder: (_, __) => const PlantsPage())]),
          StatefulShellBranch(routes: [GoRoute(path: '/calendar', builder: (_, __) => const CalendarPage())]),
          StatefulShellBranch(routes: [GoRoute(path: '/postharvest', builder: (_, __) => const PostharvestPage())]),
          StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (_, __) => const ProfilePage())]),
        ],
      ),
      GoRoute(path: '/plant/new', builder: (_, __) => const PlantFormPage()),
      GoRoute(path: '/plant/:id', builder: (_, s) => PlantDetailPage(plantId: s.pathParameters['id']!)),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsPage()),
      GoRoute(path: '/location', builder: (_, __) => const LocationPage()),
      GoRoute(path: '/assistant', builder: (_, __) => const AssistantPage()),
      GoRoute(path: '/stats', builder: (_, __) => const StatsPage()),
      GoRoute(path: '/workspace', builder: (_, __) => const WorkspaceManagementPage()),
      GoRoute(path: '/products', builder: (_, __) => const ProductsPage()),
    ],
  );
});

