import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/presentation/auth/login_screen.dart';
import 'package:suvamove/presentation/auth/register_screen.dart';
import 'package:suvamove/presentation/body_map/body_map_screen.dart';
import 'package:suvamove/presentation/breaks/breaks_screen.dart';
import 'package:suvamove/presentation/home_shell/home_shell.dart';
import 'package:suvamove/presentation/insights/insights_screen.dart';
import 'package:suvamove/presentation/insights/pain_history_screen.dart';
import 'package:suvamove/presentation/onboarding/onboarding_screen.dart';
import 'package:suvamove/presentation/profile/profile_screen.dart';
import 'package:suvamove/presentation/routines/routine_builder_screen.dart';
import 'package:suvamove/presentation/routines/routine_detail_screen.dart';
import 'package:suvamove/presentation/routines/routines_screen.dart';
import 'package:suvamove/presentation/session/session_screen.dart';

/// Provides the application's [GoRouter] configuration.
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/session/:id',
        builder: (context, state) => SessionScreen(
          sessionId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/routine/:id',
        builder: (context, state) => RoutineDetailScreen(
          routineId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/routine-builder',
        builder: (context, state) => const RoutineBuilderScreen(),
      ),
      GoRoute(
        path: '/pain-history',
        builder: (context, state) => const PainHistoryScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return HomeShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/body',
                builder: (context, state) => const BodyMapScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/routines',
                builder: (context, state) => const RoutinesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/breaks',
                builder: (context, state) => const BreaksScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/insights',
                builder: (context, state) => const InsightsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
