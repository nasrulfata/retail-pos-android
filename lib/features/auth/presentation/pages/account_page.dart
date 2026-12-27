import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/theme/theme_provider.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).currentUser;
    final themeMode = ref.watch(themeModeProvider);
    final theme = Theme.of(context);

    if (user == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Akun & Keamanan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: CircleAvatar(
                child: Text(user.fullName.isNotEmpty ? user.fullName[0] : 'U'),
              ),
              title: Text(
                user.fullName,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              subtitle: Text('@${user.username} • Role: ${user.roleName}'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                if (PermissionGuard.hasPermission(
                      user,
                      PermissionCode.posAccess,
                    ) ||
                    PermissionGuard.hasPermission(
                      user,
                      PermissionCode.reportsView,
                    )) ...[
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: const Text('Riwayat Invoice Penjualan'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/invoices'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.customersManage,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.people_outline),
                    title: const Text('Data Pelanggan'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/customers'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.suppliersManage,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.local_shipping_outlined),
                    title: const Text('Data Supplier'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/suppliers'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.inventoryView,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.warehouse_outlined),
                    title: const Text('Inventory & Stock Opname'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/inventory'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.purchasesManage,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.shopping_bag_outlined),
                    title: const Text('Pembelian (Stok Masuk)'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/purchases'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                      user,
                      PermissionCode.returnsManage,
                    ) ||
                    PermissionGuard.hasPermission(
                      user,
                      PermissionCode.posVoid,
                    )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.assignment_return_outlined),
                    title: const Text('Retur & Void Transaksi'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/returns'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.reportsView,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.bar_chart_outlined),
                    title: const Text('Laporan & Export PDF/Excel'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/reports'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.printerManage,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.print_outlined),
                    title: const Text('Pengaturan Printer ESC/POS'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/printers'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.settingsManage,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.store_outlined),
                    title: const Text('Pengaturan Toko'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/settings'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('Pengaturan Pembayaran (Bank & QRIS)'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/settings/payments'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.backupRestore,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: const Text('Backup & Restore Database'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/backup'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.auditLogsView,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.verified_user_outlined),
                    title: const Text('Audit Log Aktivitas'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/audit-logs'),
                  ),
                ],
                if (PermissionGuard.hasPermission(
                  user,
                  PermissionCode.usersManage,
                )) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.manage_accounts_outlined),
                    title: const Text('Manajemen Pengguna'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/users'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.dark_mode_outlined),
                  title: const Text('Mode Gelap'),
                  value: themeMode == ThemeMode.dark,
                  onChanged: (_) =>
                      ref.read(themeModeProvider.notifier).toggle(),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.password_outlined),
                  title: const Text('Ganti Password'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showChangePasswordDialog(context, ref, user.id),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.pin_outlined),
                  title: const Text('Ganti PIN'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showChangePinDialog(context, ref, user.id),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Kunci Layar Sekarang'),
                  onTap: () => ref.read(authProvider.notifier).lockSession(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.logout),
            label: const Text('Logout'),
            onPressed: () async {
              final confirmed = await showConfirmDialog(
                context: context,
                title: 'Konfirmasi Logout',
                message: 'Apakah Anda yakin ingin keluar dari sesi saat ini?',
                confirmLabel: 'Logout',
                isDestructive: true,
              );
              if (confirmed) {
                await ref.read(authProvider.notifier).logout();
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showChangePasswordDialog(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ganti Password'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: currentCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password Lama'),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: newCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password Baru'),
                validator: (v) =>
                    (v == null || v.length < 6) ? 'Minimal 6 karakter' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(authRepositoryProvider).changePassword(
                      userId: userId,
                      currentPassword: currentCtrl.text,
                      newPassword: newCtrl.text,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Password berhasil diubah.')),
                  );
                }
              } on AppFailure catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.message)),
                  );
                }
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _showChangePinDialog(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final currentPassCtrl = TextEditingController();
    final newPinCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ganti PIN'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: currentPassCtrl,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Konfirmasi Password'),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: newPinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration:
                    const InputDecoration(labelText: 'PIN Baru (4-6 digit)'),
                validator: (v) =>
                    (v == null || !RegExp(r'^\d{4,6}$').hasMatch(v))
                        ? 'PIN harus 4-6 digit'
                        : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(authRepositoryProvider).changePin(
                      userId: userId,
                      currentPassword: currentPassCtrl.text,
                      newPin: newPinCtrl.text,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('PIN berhasil diubah.')),
                  );
                }
              } on AppFailure catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.message)),
                  );
                }
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}
