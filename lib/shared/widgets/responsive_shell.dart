import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/theme/app_theme.dart';
import 'package:retail_pos/core/theme/theme_provider.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';

class NavDestinationItem {
  const NavDestinationItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.route,
    this.requiredPermission,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String route;
  final String? requiredPermission;
}

class ResponsiveShell extends ConsumerWidget {
  const ResponsiveShell({
    super.key,
    required this.currentLocation,
    required this.child,
  });

  final String currentLocation;
  final Widget child;

  static const List<NavDestinationItem> _allDestinations = [
    NavDestinationItem(
      label: 'Menu',
      icon: Icons.apps_outlined,
      selectedIcon: Icons.apps,
      route: '/menu',
    ),
    NavDestinationItem(
      label: 'Dashboard',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
      route: '/dashboard',
    ),
    NavDestinationItem(
      label: 'Kasir',
      icon: Icons.point_of_sale_outlined,
      selectedIcon: Icons.point_of_sale,
      route: '/pos',
      requiredPermission: PermissionCode.posAccess,
    ),
    NavDestinationItem(
      label: 'Invoice',
      icon: Icons.description_outlined,
      selectedIcon: Icons.description,
      route: '/invoices',
      requiredPermission: PermissionCode.posAccess,
    ),
    NavDestinationItem(
      label: 'Shift',
      icon: Icons.lock_clock_outlined,
      selectedIcon: Icons.lock_clock,
      route: '/shift',
      requiredPermission: PermissionCode.shiftManageOwn,
    ),
    NavDestinationItem(
      label: 'Produk',
      icon: Icons.inventory_2_outlined,
      selectedIcon: Icons.inventory_2,
      route: '/products',
      requiredPermission: PermissionCode.productsView,
    ),
    NavDestinationItem(
      label: 'Inventory',
      icon: Icons.warehouse_outlined,
      selectedIcon: Icons.warehouse,
      route: '/inventory',
      requiredPermission: PermissionCode.inventoryView,
    ),
    NavDestinationItem(
      label: 'Pembelian',
      icon: Icons.shopping_bag_outlined,
      selectedIcon: Icons.shopping_bag,
      route: '/purchases',
      requiredPermission: PermissionCode.purchasesManage,
    ),
    NavDestinationItem(
      label: 'Retur',
      icon: Icons.assignment_return_outlined,
      selectedIcon: Icons.assignment_return,
      route: '/returns',
      requiredPermission: PermissionCode.returnsManage,
    ),
    NavDestinationItem(
      label: 'Laporan',
      icon: Icons.bar_chart_outlined,
      selectedIcon: Icons.bar_chart,
      route: '/reports',
      requiredPermission: PermissionCode.reportsView,
    ),
    NavDestinationItem(
      label: 'Pelanggan',
      icon: Icons.people_outline,
      selectedIcon: Icons.people,
      route: '/customers',
      requiredPermission: PermissionCode.customersManage,
    ),
    NavDestinationItem(
      label: 'Supplier',
      icon: Icons.local_shipping_outlined,
      selectedIcon: Icons.local_shipping,
      route: '/suppliers',
      requiredPermission: PermissionCode.suppliersManage,
    ),
    NavDestinationItem(
      label: 'Pengguna',
      icon: Icons.manage_accounts_outlined,
      selectedIcon: Icons.manage_accounts,
      route: '/users',
      requiredPermission: PermissionCode.usersManage,
    ),
    NavDestinationItem(
      label: 'Akun',
      icon: Icons.person_outline,
      selectedIcon: Icons.person,
      route: '/account',
    ),
  ];

  static const Set<String> _mobilePrimaryRoutes = {
    '/dashboard',
    '/pos',
    '/shift',
    '/products',
    '/account',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).currentUser;
    final themeMode = ref.watch(themeModeProvider);
    final isTablet = AppBreakpoints.isTablet(context);

    final destinations = _allDestinations.where((item) {
      if (!isTablet && !_mobilePrimaryRoutes.contains(item.route)) {
        return false;
      }
      if (item.requiredPermission == null) return true;
      return PermissionGuard.hasPermission(user, item.requiredPermission!);
    }).toList();

    var selectedIndex = destinations.indexWhere(
      (d) => currentLocation.startsWith(d.route),
    );
    if (selectedIndex < 0) selectedIndex = 0;

    if (isTablet) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: selectedIndex,
              onDestinationSelected: (idx) =>
                  context.go(destinations[idx].route),
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  children: [
                    Icon(
                      Icons.storefront_rounded,
                      color: Theme.of(context).colorScheme.primary,
                      size: 32,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'POS',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Ganti Tema',
                          icon: Icon(
                            themeMode == ThemeMode.dark
                                ? Icons.light_mode
                                : Icons.dark_mode,
                          ),
                          onPressed: () =>
                              ref.read(themeModeProvider.notifier).toggle(),
                        ),
                        IconButton(
                          tooltip: 'Kunci Layar',
                          icon: const Icon(Icons.lock_outline),
                          onPressed: () =>
                              ref.read(authProvider.notifier).lockSession(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              destinations: destinations
                  .map(
                    (d) => NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: Text(d.label),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(thickness: 1, width: 1),
            Expanded(child: child),
          ],
        ),
      );
    }

    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (idx) => context.go(destinations[idx].route),
        destinations: destinations
            .map(
              (d) => NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              ),
            )
            .toList(),
      ),
    );
  }
}
