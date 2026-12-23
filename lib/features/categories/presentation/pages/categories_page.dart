import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/categories/domain/entities/category_entity.dart';
import 'package:retail_pos/features/categories/presentation/providers/master_taxonomy_providers.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class CategoriesPage extends ConsumerWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(categoriesListProvider);
    final actor = ref.watch(authProvider).currentUser;
    final canManage =
        PermissionGuard.hasPermission(actor, PermissionCode.productsManage);

    return Scaffold(
      appBar: AppBar(title: const Text('Kategori Produk')),
      floatingActionButton: (canManage && actor != null)
          ? FloatingActionButton.extended(
              onPressed: () => _showCategoryDialog(context, ref, actor),
              icon: const Icon(Icons.add),
              label: const Text('Tambah Kategori'),
            )
          : null,
      body: categoriesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(categoriesListProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.category_outlined,
              title: 'Belum ada kategori',
              subtitle: 'Tambahkan kategori untuk mengelompokkan produk toko.',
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
                  leading: const CircleAvatar(
                    child: Icon(Icons.category_outlined),
                  ),
                  title: Text(item.name),
                  subtitle: item.description.isEmpty
                      ? null
                      : Text(item.description),
                  trailing: (canManage && actor != null)
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _showCategoryDialog(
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
                                  title: 'Hapus Kategori',
                                  message:
                                      'Hapus kategori "${item.name}"? Produk terkait tidak terhapus.',
                                  isDestructive: true,
                                );
                                if (!confirmed) return;
                                await ref
                                    .read(categoryRepositoryProvider)
                                    .delete(actor: actor, id: item.id);
                                ref.invalidate(categoriesListProvider);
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

  Future<void> _showCategoryDialog(
    BuildContext context,
    WidgetRef ref,
    UserEntity actor, {
    CategoryEntity? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Tambah Kategori' : 'Edit Kategori'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Kategori'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi (Opsional)',
                ),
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
                final repo = ref.read(categoryRepositoryProvider);
                if (existing == null) {
                  await repo.create(
                    actor: actor,
                    name: nameCtrl.text,
                    description: descCtrl.text,
                  );
                } else {
                  await repo.update(
                    actor: actor,
                    id: existing.id,
                    name: nameCtrl.text,
                    description: descCtrl.text,
                    isActive: existing.isActive,
                  );
                }
                ref.invalidate(categoriesListProvider);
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
