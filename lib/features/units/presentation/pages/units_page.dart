import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/categories/presentation/providers/master_taxonomy_providers.dart';
import 'package:retail_pos/features/units/domain/entities/unit_entity.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class UnitsPage extends ConsumerWidget {
  const UnitsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unitsAsync = ref.watch(unitsListProvider);
    final actor = ref.watch(authProvider).currentUser;
    final canManage =
        PermissionGuard.hasPermission(actor, PermissionCode.productsManage);

    return Scaffold(
      appBar: AppBar(title: const Text('Satuan Produk')),
      floatingActionButton: (canManage && actor != null)
          ? FloatingActionButton.extended(
              onPressed: () => _showUnitDialog(context, ref, actor),
              icon: const Icon(Icons.add),
              label: const Text('Tambah Satuan'),
            )
          : null,
      body: unitsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(unitsListProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.straighten_outlined,
              title: 'Belum ada satuan',
              subtitle: 'Contoh satuan: PCS, DUS, KG, LITER, PACK.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = items[index];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      item.code.length > 3
                          ? item.code.substring(0, 3)
                          : item.code,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  title: Text(item.name),
                  subtitle: Text('Kode: ${item.code}'),
                  trailing: (canManage && actor != null)
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _showUnitDialog(
                                context,
                                ref,
                                actor,
                                existing: item,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                final confirmed = await showConfirmDialog(
                                  context: context,
                                  title: 'Hapus Satuan',
                                  message: 'Hapus satuan "${item.name}"?',
                                  isDestructive: true,
                                );
                                if (!confirmed) return;
                                await ref
                                    .read(unitRepositoryProvider)
                                    .delete(actor: actor, id: item.id);
                                ref.invalidate(unitsListProvider);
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
    );
  }

  Future<void> _showUnitDialog(
    BuildContext context,
    WidgetRef ref,
    UserEntity actor, {
    UnitEntity? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Tambah Satuan' : 'Edit Satuan'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Kode Satuan (misal: PCS)',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Satuan (misal: Pieces)',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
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
                final repo = ref.read(unitRepositoryProvider);
                if (existing == null) {
                  await repo.create(
                    actor: actor,
                    code: codeCtrl.text,
                    name: nameCtrl.text,
                  );
                } else {
                  await repo.update(
                    actor: actor,
                    id: existing.id,
                    code: codeCtrl.text,
                    name: nameCtrl.text,
                    isActive: existing.isActive,
                  );
                }
                ref.invalidate(unitsListProvider);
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
