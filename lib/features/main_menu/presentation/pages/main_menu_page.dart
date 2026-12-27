import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/cash_shift/domain/entities/cash_shift_entity.dart';
import 'package:retail_pos/features/cash_shift/presentation/providers/cash_shift_provider.dart';
import 'package:retail_pos/features/main_menu/presentation/providers/main_menu_provider.dart';
import 'package:retail_pos/features/settings/domain/entities/settings_entities.dart';
import 'package:retail_pos/features/settings/presentation/providers/settings_provider.dart';

class _MainMenuItem {
  const _MainMenuItem({
    required this.label,
    required this.icon,
    required this.color,
    required this.route,
    this.permission,
    this.altPermission,
  });

  final String label;
  final IconData icon;
  final Color color;
  final String route;
  final String? permission;
  final String? altPermission;
}

class MainMenuPage extends ConsumerStatefulWidget {
  const MainMenuPage({super.key});

  @override
  ConsumerState<MainMenuPage> createState() => _MainMenuPageState();
}

class _MainMenuPageState extends ConsumerState<MainMenuPage> {
  late DateTime _now;
  Timer? _clockTimer;

  static const List<_MainMenuItem> _menuItems = [
    _MainMenuItem(
      label: 'Kasir',
      icon: Icons.point_of_sale,
      color: Color(0xFF0D9488),
      route: '/pos',
      permission: PermissionCode.posAccess,
    ),
    _MainMenuItem(
      label: 'Produk',
      icon: Icons.inventory_2,
      color: Color(0xFF2563EB),
      route: '/products',
      permission: PermissionCode.productsView,
    ),
    _MainMenuItem(
      label: 'Kategori',
      icon: Icons.category,
      color: Color(0xFF7C3AED),
      route: '/categories',
      permission: PermissionCode.categoriesManage,
    ),
    _MainMenuItem(
      label: 'Satuan',
      icon: Icons.straighten,
      color: Color(0xFF6366F1),
      route: '/units',
      permission: PermissionCode.categoriesManage,
    ),
    _MainMenuItem(
      label: 'Stok',
      icon: Icons.warehouse,
      color: Color(0xFFD97706),
      route: '/inventory',
      permission: PermissionCode.inventoryView,
    ),
    _MainMenuItem(
      label: 'Pelanggan',
      icon: Icons.people,
      color: Color(0xFF0891B2),
      route: '/customers',
      permission: PermissionCode.customersManage,
    ),
    _MainMenuItem(
      label: 'Supplier',
      icon: Icons.local_shipping,
      color: Color(0xFF4F46E5),
      route: '/suppliers',
      permission: PermissionCode.suppliersManage,
    ),
    _MainMenuItem(
      label: 'Pembelian',
      icon: Icons.shopping_bag,
      color: Color(0xFF059669),
      route: '/purchases',
      permission: PermissionCode.purchasesManage,
    ),
    _MainMenuItem(
      label: 'Retur',
      icon: Icons.assignment_return,
      color: Color(0xFFDC2626),
      route: '/returns',
      permission: PermissionCode.returnsManage,
      altPermission: PermissionCode.posVoid,
    ),
    _MainMenuItem(
      label: 'Riwayat',
      icon: Icons.receipt_long,
      color: Color(0xFFEA580C),
      route: '/invoices',
      permission: PermissionCode.posAccess,
      altPermission: PermissionCode.reportsView,
    ),
    _MainMenuItem(
      label: 'Laporan',
      icon: Icons.bar_chart,
      color: Color(0xFF0284C7),
      route: '/reports',
      permission: PermissionCode.reportsView,
    ),
    _MainMenuItem(
      label: 'Dashboard',
      icon: Icons.dashboard,
      color: Color(0xFF0F766E),
      route: '/dashboard',
    ),
    _MainMenuItem(
      label: 'Printer',
      icon: Icons.print,
      color: Color(0xFF475569),
      route: '/printers',
      permission: PermissionCode.printerManage,
    ),
    _MainMenuItem(
      label: 'Pembayaran',
      icon: Icons.account_balance_wallet,
      color: Color(0xFF16A34A),
      route: '/settings/payments',
      permission: PermissionCode.settingsManage,
    ),
    _MainMenuItem(
      label: 'Pengguna',
      icon: Icons.manage_accounts,
      color: Color(0xFF9333EA),
      route: '/users',
      permission: PermissionCode.usersManage,
    ),
    _MainMenuItem(
      label: 'Backup',
      icon: Icons.backup,
      color: Color(0xFF334155),
      route: '/backup',
      permission: PermissionCode.backupRestore,
    ),
    _MainMenuItem(
      label: 'Pengaturan',
      icon: Icons.settings,
      color: Color(0xFF64748B),
      route: '/settings',
      permission: PermissionCode.settingsManage,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  bool _canAccess(UserEntity? user, _MainMenuItem item) {
    if (item.permission == null) return true;
    if (PermissionGuard.hasPermission(user, item.permission!)) return true;
    if (item.altPermission != null &&
        PermissionGuard.hasPermission(user, item.altPermission!)) {
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).currentUser;
    final storeAsync = ref.watch(storeSettingsProvider);
    final shiftAsync = ref.watch(activeShiftProvider);
    final overviewAsync = ref.watch(mainMenuOverviewProvider);

    final visibleMenus =
        _menuItems.where((item) => _canAccess(user, item)).toList();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.storefront,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    AppConstants.appName,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    DateFormat('EEEE, d MMM yyyy • HH:mm', 'id_ID')
                        .format(_now),
                    style: Theme.of(context).textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Data',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(storeSettingsProvider);
              ref.invalidate(activeShiftProvider);
              ref.invalidate(mainMenuOverviewProvider);
            },
          ),
          IconButton(
            tooltip: 'Akun',
            icon: const Icon(Icons.person_outline),
            onPressed: () => context.go('/account'),
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authProvider.notifier).logout(),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isTablet = constraints.maxWidth >= 900;
          final store = storeAsync.valueOrNull;
          final shift = shiftAsync.valueOrNull;
          final overview = overviewAsync.valueOrNull;

          final leftColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StoreAndUserCard(
                store: store,
                user: user,
                onEditProfile: () => context.go('/account'),
              ),
              const SizedBox(height: 12),
              _NotificationsCard(
                user: user,
                shift: shift,
                overview: overview,
              ),
              const SizedBox(height: 12),
              _ShiftStatusCard(
                shift: shift,
                cashierName: user?.fullName ?? '-',
                onOpenShift: () => context.go('/shift'),
                onOpenPos: () => context.go('/pos'),
              ),
              const SizedBox(height: 12),
              _TodaySummaryGrid(overview: overview),
            ],
          );

          final menuSection = _MainMenuGridSection(
            items: visibleMenus,
            crossAxisCount: isTablet ? 4 : 3,
          );

          if (isTablet) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 4, child: leftColumn),
                  const SizedBox(width: 16),
                  Expanded(flex: 6, child: menuSection),
                ],
              ),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                leftColumn,
                const SizedBox(height: 16),
                menuSection,
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StoreAndUserCard extends StatelessWidget {
  const _StoreAndUserCard({
    required this.store,
    required this.user,
    required this.onEditProfile,
  });

  final StoreSettingsEntity? store;
  final UserEntity? user;
  final VoidCallback onEditProfile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final logoPath = store?.logoPath ?? '';
    final hasLogo = logoPath.isNotEmpty && File(logoPath).existsSync();
    final initials = (user?.fullName ?? 'U').trim().isNotEmpty
        ? (user!.fullName.trim()[0]).toUpperCase()
        : 'U';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: hasLogo
                      ? Image.file(
                          File(logoPath),
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          width: 48,
                          height: 48,
                          color: theme.colorScheme.primaryContainer,
                          child: Icon(
                            Icons.store,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        store?.storeName ?? AppConstants.appName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if ((store?.address ?? '').isNotEmpty)
                        Text(
                          store!.address,
                          style: theme.textTheme.bodySmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: theme.colorScheme.secondaryContainer,
                  child: Text(
                    initials,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.fullName ?? '-',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '@${user?.username ?? '-'} • ${user?.roleName ?? '-'}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: onEditProfile,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Profil'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationsCard extends StatelessWidget {
  const _NotificationsCard({
    required this.user,
    required this.shift,
    required this.overview,
  });

  final UserEntity? user;
  final CashShiftEntity? shift;
  final MainMenuOverview? overview;

  @override
  Widget build(BuildContext context) {
    final alerts = <_NotificationEntry>[];
    if (shift == null || !shift!.isOpen) {
      if (PermissionGuard.hasPermission(user, PermissionCode.shiftManageOwn)) {
        alerts.add(
          const _NotificationEntry(
            icon: Icons.lock_clock,
            color: Colors.orange,
            text: 'Shift kasir belum dibuka. Ketuk untuk buka shift.',
            route: '/shift',
          ),
        );
      }
    }
    if (overview != null) {
      if (!overview!.hasBackup &&
          PermissionGuard.hasPermission(user, PermissionCode.backupRestore)) {
        alerts.add(
          const _NotificationEntry(
            icon: Icons.cloud_off,
            color: Colors.red,
            text: 'Belum pernah melakukan backup database.',
            route: '/backup',
          ),
        );
      }
      if (overview!.lowStockCount > 0 &&
          PermissionGuard.hasPermission(user, PermissionCode.inventoryView)) {
        alerts.add(
          _NotificationEntry(
            icon: Icons.warning_amber,
            color: Colors.amber.shade800,
            text: '${overview!.lowStockCount} produk stok menipis / habis.',
            route: '/inventory',
          ),
        );
      }
      if (overview!.heldSalesCount > 0 &&
          PermissionGuard.hasPermission(user, PermissionCode.posAccess)) {
        alerts.add(
          _NotificationEntry(
            icon: Icons.pause_circle_outline,
            color: Colors.blue,
            text: '${overview!.heldSalesCount} transaksi tertunda (Hold).',
            route: '/pos',
          ),
        );
      }
    }

    if (alerts.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Text(
                'Notifikasi Sistem',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
            ...alerts.map(
              (a) => ListTile(
                dense: true,
                leading: Icon(a.icon, color: a.color),
                title: Text(a.text),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => context.go(a.route),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationEntry {
  const _NotificationEntry({
    required this.icon,
    required this.color,
    required this.text,
    required this.route,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String route;
}

class _ShiftStatusCard extends StatelessWidget {
  const _ShiftStatusCard({
    required this.shift,
    required this.cashierName,
    required this.onOpenShift,
    required this.onOpenPos,
  });

  final CashShiftEntity? shift;
  final String cashierName;
  final VoidCallback onOpenShift;
  final VoidCallback onOpenPos;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isOpen = shift != null && shift!.isOpen;

    return Card(
      color: isOpen
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
          : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: isOpen ? onOpenPos : onOpenShift,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: isOpen ? Colors.green : Colors.orange,
                foregroundColor: Colors.white,
                child: Icon(isOpen ? Icons.point_of_sale : Icons.lock_open),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: isOpen
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'Shift Aktif',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'BUKA',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text('Kasir: $cashierName'),
                          Text(
                            'Mulai: ${DateTimeHelper.formatDateTime(shift!.openedAt)}',
                            style: theme.textTheme.bodySmall,
                          ),
                          Text(
                            'Modal Awal: ${CurrencyFormatter.formatIdr(shift!.openingCash)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      )
                    : const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Shift Kasir Belum Dibuka',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text('Tap untuk mulai shift kasir'),
                        ],
                      ),
              ),
              FilledButton(
                onPressed: isOpen ? onOpenPos : onOpenShift,
                child: Text(isOpen ? 'Kasir' : 'Buka Kasir'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodaySummaryGrid extends StatelessWidget {
  const _TodaySummaryGrid({required this.overview});

  final MainMenuOverview? overview;

  @override
  Widget build(BuildContext context) {
    final data = overview;
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.9,
      children: [
        _SummaryTile(
          label: 'Penjualan Hari Ini',
          value: CurrencyFormatter.formatIdr(data?.todaySales ?? 0),
          icon: Icons.payments_outlined,
          color: const Color(0xFF0D9488),
        ),
        _SummaryTile(
          label: 'Jumlah Transaksi',
          value: '${data?.todayTransactions ?? 0}',
          icon: Icons.receipt_outlined,
          color: const Color(0xFF2563EB),
        ),
        _SummaryTile(
          label: 'Stok Menipis',
          value: '${data?.lowStockCount ?? 0}',
          icon: Icons.warning_amber_outlined,
          color: const Color(0xFFD97706),
        ),
        _SummaryTile(
          label: 'Pengeluaran Hari Ini',
          value: CurrencyFormatter.formatIdr(data?.todayExpenses ?? 0),
          icon: Icons.money_off_outlined,
          color: const Color(0xFFDC2626),
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _MainMenuGridSection extends StatelessWidget {
  const _MainMenuGridSection({
    required this.items,
    required this.crossAxisCount,
  });

  final List<_MainMenuItem> items;
  final int crossAxisCount;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Menu Utama',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 10,
                mainAxisSpacing: 12,
                childAspectRatio: 0.95,
              ),
              itemBuilder: (context, index) {
                final item = items[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => context.go(item.route),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: item.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(item.icon, color: item.color, size: 26),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
