import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/session.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/splash_screen.dart';
import '../../features/exercises/exercise_detail_screen.dart';
import '../../features/exercises/schedule_screen.dart';
import '../../features/feedback/feedback_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/home/main_shell.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/history/history_screen.dart';
import '../../features/history/session_result_screen.dart';
import '../../features/profile/health_profile_screen.dart';
import '../../features/profile/profile_overview_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/training/training_screen.dart';
import '../providers.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;
      if (auth.isLoading && !auth.hasValue) return loc == '/splash' ? null : '/splash';
      final loggedIn = auth.value != null;
      if (!loggedIn) return loc == '/login' ? null : '/login';
      if (loc == '/login' || loc == '/splash') return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => MainShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/schedule', builder: (_, _) => const ScheduleScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/history', builder: (_, _) => const HistoryScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
          ]),
        ],
      ),
      GoRoute(
        path: '/exercise/:id',
        builder: (_, s) => ExerciseDetailScreen(assignmentId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/training/:id',
        builder: (_, s) => TrainingScreen(assignmentId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/session/:id',
        builder: (_, s) => SessionResultScreen(
          sessionId: s.pathParameters['id']!,
          initial: s.extra as SessionResult?,
        ),
      ),
      GoRoute(path: '/feedback', builder: (_, _) => const FeedbackScreen()),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/health-profile', builder: (_, _) => const HealthProfileScreen()),
      GoRoute(path: '/profile/overview', builder: (_, _) => const ProfileOverviewScreen()),
    ],
  );
});
