import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/customers/domain/entities/customer_entity.dart';
import 'package:retail_pos/features/customers/presentation/providers/partners_providers.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class CustomersPage extends ConsumerWidget {
  const CustomersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customersAsync = ref.watch(customersListProvider);
    final actor = ref.watch(authProvider).currentUser;
    final canManage =
        PermissionGuard.hasPermission(actor, PermissionCode.customersManage);

    return Scaffold(
      appBar: AppBar(title: const Text('Pelanggan')),
      floatingActionButton: (canManage && actor != null)
          ? FloatingActionButton.extended(
              onPressed: () => _showCustomerDialog(context, ref, actor),
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Tambah Pelanggan'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Cari nama, kode, atau telepon...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) =>
                  ref.read(customerQueryProvider.notifier).state = v,
            ),
          ),
          Expanded(
            child: customersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(customersListProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.people_outline,
                    title: 'Tidak ada pelanggan ditemukan',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final c = items[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Icon(
                            c.isGeneral
                                ? Icons.store_outlined
                                : Icons.person_outline,
                          ),
                        ),
                        title: Text(c.name),
                        subtitle: Text(
                          '${c.code}${c.phone.isNotEmpty ? ' • ${c.phone}' : ''}'
                          '\n${c.transactionCount} transaksi • ${CurrencyFormatter.formatIdr(c.totalSpent)}',
                        ),
                        isThreeLine: true,
                        trailing: (canManage && actor != null && !c.isGeneral)
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () => _showCustomerDialog(
                                      context,
                                      ref,
                                      actor,
                                      existing: c,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () async {
                                      final ok = await showConfirmDialog(
                                        context: context,
                                        title: 'Hapus Pelanggan',
                                        message: 'Hapus pelanggan "${c.name}"?',
                                        isDestructive: true,
                                      );
                                      if (!ok) return;
                                      await ref
                                          .read(customerRepositoryProvider)
                                          .delete(actor: actor, id: c.id);
                                      ref.invalidate(customersListProvider);
                                    },
                                  ),
                                ],
                              )
                            : null,
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showCustomerDialog(
    BuildContext context,
    WidgetRef ref,
    UserEntity actor, {
    CustomerEntity? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final codeCtrl = TextEditingController(
      text: existing?.code ??
          'CUST-${DateTime.now().millisecondsSinceEpoch % 10000}',
    );
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Tambah Pelanggan' : 'Edit Pelanggan'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(labelText: 'Kode'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telepon'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(labelText: 'Alamat'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Catatan'),
                ),
              ],
            ),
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
                final repo = ref.read(customerRepositoryProvider);
                if (existing == null) {
                  await repo.create(
                    actor: actor,
                    code: codeCtrl.text,
                    name: nameCtrl.text,
                    phone: phoneCtrl.text,
                    address: addressCtrl.text,
                    notes: notesCtrl.text,
                  );
                } else {
                  await repo.update(
                    actor: actor,
                    id: existing.id,
                    code: codeCtrl.text,
                    name: nameCtrl.text,
                    phone: phoneCtrl.text,
                    address: addressCtrl.text,
                    notes: notesCtrl.text,
                  );
                }
                ref.invalidate(customersListProvider);
                if (ctx.mounted) Navigator.of(ctx).pop();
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
