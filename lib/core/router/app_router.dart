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
import 'package:retail_pos/features/backup/presentation/pages/backup_page.dart';
import 'package:retail_pos/features/cash_shift/presentation/pages/shift_page.dart';
import 'package:retail_pos/features/categories/presentation/pages/categories_page.dart';
import 'package:retail_pos/features/customers/presentation/pages/customers_page.dart';
import 'package:retail_pos/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:retail_pos/features/inventory/presentation/pages/inventory_page.dart';
import 'package:retail_pos/features/invoices/presentation/pages/invoice_history_page.dart';
import 'package:retail_pos/features/main_menu/presentation/pages/main_menu_page.dart';
import 'package:retail_pos/features/pos/presentation/pages/pos_page.dart';
import 'package:retail_pos/features/printer/presentation/pages/printer_settings_page.dart';
import 'package:retail_pos/features/products/presentation/pages/products_page.dart';
import 'package:retail_pos/features/purchases/presentation/pages/purchases_page.dart';
import 'package:retail_pos/features/reports/presentation/pages/reports_page.dart';
import 'package:retail_pos/features/returns/presentation/pages/returns_page.dart';
import 'package:retail_pos/features/settings/presentation/pages/audit_logs_page.dart';
import 'package:retail_pos/features/settings/presentation/pages/payment_settings_page.dart';
import 'package:retail_pos/features/settings/presentation/pages/store_settings_page.dart';
import 'package:retail_pos/features/suppliers/presentation/pages/suppliers_page.dart';
import 'package:retail_pos/features/units/presentation/pages/units_page.dart';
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
            return '/menu';
          }
          if (location == '/pos' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.posAccess,
              )) {
            return '/dashboard';
          }
          if (location == '/invoices' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.posAccess,
              ) &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.reportsView,
              )) {
            return '/dashboard';
          }
          if (location == '/shift' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.shiftManageOwn,
              )) {
            return '/dashboard';
          }
          if (location == '/printers' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.printerManage,
              )) {
            return '/dashboard';
          }
          if (location == '/inventory' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.inventoryView,
              )) {
            return '/dashboard';
          }
          if (location == '/purchases' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.purchasesManage,
              )) {
            return '/dashboard';
          }
          if (location == '/returns' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.returnsManage,
              ) &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.posVoid,
              )) {
            return '/dashboard';
          }
          if (location == '/reports' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.reportsView,
              )) {
            return '/dashboard';
          }
          if ((location == '/settings' || location == '/settings/payments') &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.settingsManage,
              )) {
            return '/menu';
          }
          if (location == '/backup' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.backupRestore,
              )) {
            return '/dashboard';
          }
          if (location == '/audit-logs' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.auditLogsView,
              )) {
            return '/dashboard';
          }
          if (location == '/users' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.usersManage,
              )) {
            return '/dashboard';
          }
          if (location == '/products' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.productsView,
              )) {
            return '/dashboard';
          }
          if ((location == '/categories' || location == '/units') &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.productsManage,
              )) {
            return '/dashboard';
          }
          if (location == '/customers' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.customersManage,
              )) {
            return '/dashboard';
          }
          if (location == '/suppliers' &&
              !PermissionGuard.hasPermission(
                authState.currentUser,
                PermissionCode.suppliersManage,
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
            path: '/menu',
            builder: (context, state) => const MainMenuPage(),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardPage(),
          ),
          GoRoute(
            path: '/pos',
            builder: (context, state) => const PosPage(),
          ),
          GoRoute(
            path: '/invoices',
            builder: (context, state) => const InvoiceHistoryPage(),
          ),
          GoRoute(
            path: '/shift',
            builder: (context, state) => const ShiftPage(),
          ),
          GoRoute(
            path: '/products',
            builder: (context, state) => const ProductsPage(),
          ),
          GoRoute(
            path: '/categories',
            builder: (context, state) => const CategoriesPage(),
          ),
          GoRoute(
            path: '/units',
            builder: (context, state) => const UnitsPage(),
          ),
          GoRoute(
            path: '/customers',
            builder: (context, state) => const CustomersPage(),
          ),
          GoRoute(
            path: '/suppliers',
            builder: (context, state) => const SuppliersPage(),
          ),
          GoRoute(
            path: '/printers',
            builder: (context, state) => const PrinterSettingsPage(),
          ),
          GoRoute(
            path: '/inventory',
            builder: (context, state) => const InventoryPage(),
          ),
          GoRoute(
            path: '/purchases',
            builder: (context, state) => const PurchasesPage(),
          ),
          GoRoute(
            path: '/returns',
            builder: (context, state) => const ReturnsPage(),
          ),
          GoRoute(
            path: '/reports',
            builder: (context, state) => const ReportsPage(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const StoreSettingsPage(),
          ),
          GoRoute(
            path: '/settings/payments',
            builder: (context, state) => const PaymentSettingsPage(),
          ),
          GoRoute(
            path: '/backup',
            builder: (context, state) => const BackupPage(),
          ),
          GoRoute(
            path: '/audit-logs',
            builder: (context, state) => const AuditLogsPage(),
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
