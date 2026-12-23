import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/features/auth/presentation/pages/account_page.dart';
import 'package:retail_pos/features/auth/presentation/pages/lock_screen_page.dart';
import 'package:retail_pos/features/auth/presentation/pages/login_page.dart';
import 'package:retail_pos/features/auth/presentation/pages/setup_owner_page.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:retail_pos/features/users/presentation/pages/users_page.dart';
import 'package:retail_pos/shared/widgets/responsive_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authNotifier = ValueNotifier<AuthState>(ref.read(authProvider));
  ref.listen<AuthState>(authProvider, (_, next) {
    authNotifier.value = next;
  });

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: authNotifier,
    redirect: (context, state) {
      final authState = ref.read(authProvider);
      final location = state.matchedLocation;

      switch (authState.status) {
        case AuthStatus.initializing:
          return location == '/splash' ? null : '/splash';
        case AuthStatus.needsSetup:
          return location == '/setup' ? null : '/setup';
        case AuthStatus.unauthenticated:
          return location == '/login' ? null : '/login';
        case AuthStatus.locked:
          return location == '/lock' ? null : '/lock';
        case AuthStatus.authenticated:
          if (location == '/splash' ||
              location == '/setup' ||
              location == '/login' ||
              location == '/lock') {
            return '/dashboard';
          }
          if (location == '/users' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.usersManage,
              )) {
            return '/dashboard';
          }
          return null;
      }
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(
        path: '/setup',
        builder: (context, state) => const SetupOwnerPage(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: '/lock',
        builder: (context, state) => const LockScreenPage(),
      ),
      ShellRoute(
        builder: (context, state, child) => ResponsiveShell(
          currentLocation: state.matchedLocation,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardPage(),
          ),
          GoRoute(
            path: '/users',
            builder: (context, state) => const UsersPage(),
          ),
          GoRoute(
            path: '/account',
            builder: (context, state) => const AccountPage(),
          ),
        ],
      ),
    ],
  );
});
