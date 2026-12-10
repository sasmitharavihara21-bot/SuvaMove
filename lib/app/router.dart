import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/presentation/auth/login_screen.dart';
import 'package:suvamove/presentation/auth/register_screen.dart';
import 'package:suvamove/presentation/body_map/body_map_screen.dart';
import 'package:suvamove/presentation/breaks/breaks_screen.dart';
import 'package:suvamove/presentation/dev/gallery_screen.dart';
import 'package:suvamove/presentation/home_shell/home_shell.dart';
import 'package:suvamove/presentation/insights/insights_screen.dart';
import 'package:suvamove/presentation/insights/pain_history_screen.dart';
import 'package:suvamove/presentation/onboarding/onboarding_screen.dart';
import 'package:suvamove/presentation/profile/profile_screen.dart';
import 'package:suvamove/presentation/routines/routine_builder_screen.dart';
import 'package:suvamove/presentation/routines/routine_detail_screen.dart';
import 'package:suvamove/presentation/routines/routines_screen.dart';
import 'package:suvamove/presentation/session/session_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';

/// [ChangeNotifier] bridging Riverpod auth and profile streams to [GoRouter].
class RouterRefreshNotifier extends ChangeNotifier {
  /// Creates a [RouterRefreshNotifier] listening to auth and profile updates.
  RouterRefreshNotifier(Ref ref) {
    ref.listen<AsyncValue<AuthUser?>>(
      authStateProvider,
      (_, _) => notifyListeners(),
    );
    ref.listen<AsyncValue<UserProfile?>>(
      userProfileProvider,
      (_, _) => notifyListeners(),
    );
  }
}

/// Provides the application's [GoRouter] configuration with auth/onboarding guards.
final routerProvider = Provider<GoRouter>((ref) {
  final refreshListenable = RouterRefreshNotifier(ref);
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final profileState = ref.read(userProfileProvider);
      final loc = state.matchedLocation;

      if (kDebugMode && loc == '/gallery') {
        return null;
      }

      if (authState.isLoading) {
        return loc == '/splash' ? null : '/splash';
      }

      final user = authState.asData?.value;
      if (user == null) {
        if (loc == '/login' || loc == '/register') {
          return null;
        }
        return '/login';
      }

      if (profileState.isLoading) {
        return loc == '/splash' ? null : '/splash';
      }

      final profile = profileState.asData?.value;
      if (profile == null || profile.disclaimerAcceptedAt == null) {
        return loc == '/onboarding' ? null : '/onboarding';
      }

      if (loc == '/login' ||
          loc == '/register' ||
          loc == '/onboarding' ||
          loc == '/splash') {
        return '/body';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const _SplashLoadingScreen(),
      ),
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
        builder: (context, state) {
          final scale = double.tryParse(
                state.uri.queryParameters['scale'] ?? '',
              ) ??
              1.0;
          return SessionScreen(
            sessionId: state.pathParameters['id'] ?? '',
            durationScale: scale,
          );
        },
      ),
      GoRoute(
        path: '/routine/:id',
        builder: (context, state) => RoutineDetailScreen(
          routineId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/routine-builder',
        builder: (context, state) => RoutineBuilderScreen(
          routineId: state.uri.queryParameters['id'],
        ),
      ),
      GoRoute(
        path: '/pain-history',
        builder: (context, state) => const PainHistoryScreen(),
      ),
      if (kDebugMode)
        GoRoute(
          path: '/gallery',
          builder: (context, state) => const GalleryScreen(),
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

class _SplashLoadingScreen extends StatelessWidget {
  const _SplashLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Semantics(
        label: 'Loading SuvaMove',
        child: const Center(
          child: CircularProgressIndicator(),
        ),
      ),
    );
  }
}
