import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/users/presentation/providers/users_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class UsersPage extends ConsumerWidget {
  const UsersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(usersListProvider);
    final actor = ref.watch(authProvider).currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Manajemen Pengguna')),
      floatingActionButton: actor == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showAddUserDialog(context, ref, actor),
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Tambah User'),
            ),
      body: usersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(usersListProvider),
        ),
        data: (users) {
          if (users.isEmpty) {
            return const EmptyStateView(
              icon: Icons.people_outline,
              title: 'Belum ada pengguna',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: users.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final user = users[index];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      user.fullName.isNotEmpty
                          ? user.fullName[0].toUpperCase()
                          : 'U',
                    ),
                  ),
                  title: Text(user.fullName),
                  subtitle: Text('@${user.username} • ${user.roleName}'),
                  trailing: Switch(
                    value: user.isActive,
                    onChanged: (val) async {
                      if (actor == null) return;
                      try {
                        await ref.read(userRepositoryProvider).setUserActive(
                              actor: actor,
                              targetUserId: user.id,
                              isActive: val,
                            );
                        ref.invalidate(usersListProvider);
                      } on AppFailure catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.message)),
                          );
                        }
                      }
                    },
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showAddUserDialog(
    BuildContext context,
    WidgetRef ref,
    UserEntity actor,
  ) async {
    final roles = await ref.read(rolesListProvider.future);
    if (!context.mounted) return;

    final formKey = GlobalKey<FormState>();
    final fullNameCtrl = TextEditingController();
    final usernameCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    var selectedRoleId = roles.isNotEmpty ? roles.last.id : '';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Tambah Pengguna Baru'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: fullNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Lengkap',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: usernameCtrl,
                    decoration: const InputDecoration(labelText: 'Username'),
                    validator: (v) => (v == null || v.trim().length < 3)
                        ? 'Minimal 3 karakter'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedRoleId,
                    decoration: const InputDecoration(labelText: 'Role'),
                    items: roles
                        .map(
                          (r) => DropdownMenuItem(
                            value: r.id,
                            child: Text(r.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => selectedRoleId = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: passwordCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Password'),
                    validator: (v) => (v == null || v.length < 6)
                        ? 'Minimal 6 karakter'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: pinCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'PIN (Opsional, 4-6 digit)',
                    ),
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
                  await ref.read(userRepositoryProvider).createUser(
                        actor: actor,
                        username: usernameCtrl.text,
                        fullName: fullNameCtrl.text,
                        roleId: selectedRoleId,
                        password: passwordCtrl.text,
                        pin: pinCtrl.text,
                      );
                  ref.invalidate(usersListProvider);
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
      ),
    );
  }
}
