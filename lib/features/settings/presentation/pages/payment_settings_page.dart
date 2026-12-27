import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/settings/domain/entities/payment_settings_entities.dart';
import 'package:retail_pos/features/settings/presentation/providers/payment_settings_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class PaymentSettingsPage extends ConsumerStatefulWidget {
  const PaymentSettingsPage({super.key});

  @override
  ConsumerState<PaymentSettingsPage> createState() =>
      _PaymentSettingsPageState();
}

class _PaymentSettingsPageState extends ConsumerState<PaymentSettingsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _refreshAll() {
    ref.invalidate(paymentMethodsProvider);
    ref.invalidate(activePaymentMethodsProvider);
    ref.invalidate(bankAccountsProvider);
    ref.invalidate(activeBankAccountsProvider);
    ref.invalidate(qrisConfigsProvider);
    ref.invalidate(activeQrisConfigsProvider);
    ref.invalidate(showPaymentInfoOnReceiptProvider);
  }

  @override
  Widget build(BuildContext context) {
    final actor = ref.watch(authProvider).currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan Pembayaran'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Metode'),
            Tab(text: 'Rekening Bank'),
            Tab(text: 'QRIS Toko'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _MethodsTab(actor: actor, onChanged: _refreshAll),
          _BankAccountsTab(actor: actor, onChanged: _refreshAll),
          _QrisTab(actor: actor, onChanged: _refreshAll),
        ],
      ),
    );
  }
}

class _MethodsTab extends ConsumerWidget {
  const _MethodsTab({required this.actor, required this.onChanged});

  final UserEntity? actor;
  final VoidCallback onChanged;

  IconData _iconFor(String name) {
    return switch (name) {
      'account_balance' => Icons.account_balance,
      'qr_code_2' => Icons.qr_code_2,
      'credit_card' => Icons.credit_card,
      'credit_score' => Icons.credit_score,
      'account_balance_wallet' => Icons.account_balance_wallet,
      'more_horiz' => Icons.more_horiz,
      _ => Icons.payments_outlined,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final methodsAsync = ref.watch(paymentMethodsProvider);
    final showOnReceiptAsync = ref.watch(showPaymentInfoOnReceiptProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: SwitchListTile(
            title: const Text('Tampilkan Info Pembayaran di Struk Thermal'),
            subtitle: const Text(
              'Mencetak nama bank/no. rekening atau nama merchant QRIS pada struk kasir.',
            ),
            value: showOnReceiptAsync.valueOrNull ?? true,
            onChanged: actor == null
                ? null
                : (val) async {
                    try {
                      await ref
                          .read(paymentSettingsRepositoryProvider)
                          .setShowPaymentInfoOnReceipt(
                            actor: actor!,
                            show: val,
                          );
                      onChanged();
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
        const SizedBox(height: 12),
        methodsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(message: err.toString()),
          data: (methods) {
            return Column(
              children: methods
                  .map(
                    (m) => Card(
                      child: SwitchListTile(
                        secondary: Icon(_iconFor(m.iconName)),
                        title: Text(m.name),
                        subtitle: Text(m.description),
                        value: m.isActive,
                        onChanged: actor == null
                            ? null
                            : (val) async {
                                try {
                                  await ref
                                      .read(paymentSettingsRepositoryProvider)
                                      .setPaymentMethodActive(
                                        actor: actor!,
                                        methodId: m.id,
                                        isActive: val,
                                      );
                                  onChanged();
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
                  )
                  .toList(),
            );
          },
        ),
      ],
    );
  }
}

class _BankAccountsTab extends ConsumerWidget {
  const _BankAccountsTab({required this.actor, required this.onChanged});

  final UserEntity? actor;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banksAsync = ref.watch(bankAccountsProvider);

    return Scaffold(
      floatingActionButton: actor == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showBankDialog(context, ref, actor!),
              icon: const Icon(Icons.add),
              label: const Text('Tambah Rekening'),
            ),
      body: banksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(message: err.toString()),
        data: (banks) {
          if (banks.isEmpty) {
            return const EmptyStateView(
              icon: Icons.account_balance_outlined,
              title: 'Belum ada rekening bank',
              subtitle:
                  'Tambahkan rekening bank toko untuk transaksi Transfer Bank di kasir.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: banks.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final b = banks[idx];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.account_balance),
                  ),
                  title: Row(
                    children: [
                      Expanded(child: Text(b.bankName)),
                      if (b.isDefault) const Chip(label: Text('Utama')),
                    ],
                  ),
                  subtitle: Text(
                    'Nama Pemilik: ${b.accountHolder}\n'
                    'No. Rekening: ${b.accountNumber}\n'
                    'Status: ${b.isActive ? 'Aktif' : 'Nonaktif'}',
                  ),
                  isThreeLine: true,
                  trailing: actor == null
                      ? null
                      : PopupMenuButton<String>(
                          onSelected: (val) async {
                            if (val == 'edit') {
                              await _showBankDialog(
                                context,
                                ref,
                                actor!,
                                existing: b,
                              );
                            } else if (val == 'delete') {
                              await ref
                                  .read(paymentSettingsRepositoryProvider)
                                  .deleteBankAccount(actor: actor!, id: b.id);
                              onChanged();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(value: 'delete', child: Text('Hapus')),
                          ],
                        ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showBankDialog(
    BuildContext context,
    WidgetRef ref,
    UserEntity actor, {
    BankAccountEntity? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final bankCtrl = TextEditingController(text: existing?.bankName ?? '');
    final holderCtrl =
        TextEditingController(text: existing?.accountHolder ?? '');
    final numberCtrl =
        TextEditingController(text: existing?.accountNumber ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var isDefault = existing?.isDefault ?? true;
    var isActive = existing?.isActive ?? true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Tambah Rekening' : 'Edit Rekening'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: bankCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Bank (misal: Bank BCA) *',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: holderCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Pemilik Rekening *',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: numberCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nomor Rekening *',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Keterangan (Opsional)',
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Rekening Utama'),
                    value: isDefault,
                    onChanged: (v) => setState(() => isDefault = v),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Status Aktif'),
                    value: isActive,
                    onChanged: (v) => setState(() => isActive = v),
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
                  await ref
                      .read(paymentSettingsRepositoryProvider)
                      .saveBankAccount(
                        actor: actor,
                        id: existing?.id,
                        bankName: bankCtrl.text,
                        accountHolder: holderCtrl.text,
                        accountNumber: numberCtrl.text,
                        description: descCtrl.text,
                        isDefault: isDefault,
                        isActive: isActive,
                      );
                  onChanged();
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

class _QrisTab extends ConsumerWidget {
  const _QrisTab({required this.actor, required this.onChanged});

  final UserEntity? actor;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final qrisAsync = ref.watch(qrisConfigsProvider);

    return Scaffold(
      floatingActionButton: actor == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showQrisDialog(context, ref, actor!),
              icon: const Icon(Icons.qr_code_2),
              label: const Text('Tambah QRIS'),
            ),
      body: qrisAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(message: err.toString()),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyStateView(
              icon: Icons.qr_code_2,
              title: 'Belum ada QRIS toko',
              subtitle:
                  'Upload gambar QRIS resmi toko (PNG/JPG) untuk ditampilkan di kasir.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final q = list[idx];
              final hasFile = q.imagePath != null &&
                  q.imagePath!.isNotEmpty &&
                  File(q.imagePath!).existsSync();
              return Card(
                child: ListTile(
                  leading: hasFile
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.file(
                            File(q.imagePath!),
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                          ),
                        )
                      : const CircleAvatar(child: Icon(Icons.qr_code_2)),
                  title: Row(
                    children: [
                      Expanded(child: Text(q.merchantName)),
                      if (q.isDefault) const Chip(label: Text('Utama')),
                    ],
                  ),
                  subtitle: Text(
                    '${q.ownerName.isNotEmpty ? 'Pemilik: ${q.ownerName}\n' : ''}'
                    'Status: ${q.isActive ? 'Aktif' : 'Nonaktif'}',
                  ),
                  trailing: actor == null
                      ? null
                      : PopupMenuButton<String>(
                          onSelected: (val) async {
                            if (val == 'edit') {
                              await _showQrisDialog(
                                context,
                                ref,
                                actor!,
                                existing: q,
                              );
                            } else if (val == 'delete') {
                              await ref
                                  .read(paymentSettingsRepositoryProvider)
                                  .deleteQrisConfig(actor: actor!, id: q.id);
                              onChanged();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(value: 'delete', child: Text('Hapus')),
                          ],
                        ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showQrisDialog(
    BuildContext context,
    WidgetRef ref,
    UserEntity actor, {
    QrisConfigEntity? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final merchantCtrl =
        TextEditingController(text: existing?.merchantName ?? '');
    final ownerCtrl = TextEditingController(text: existing?.ownerName ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var imagePath = existing?.imagePath;
    var isDefault = existing?.isDefault ?? true;
    var isActive = existing?.isActive ?? true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Tambah QRIS Toko' : 'Edit QRIS Toko'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: merchantCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Merchant QRIS *',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: ownerCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Pemilik / Toko',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Keterangan (misal: QRIS Statis)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (imagePath != null &&
                      imagePath!.isNotEmpty &&
                      File(imagePath!).existsSync())
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Image.file(
                        File(imagePath!),
                        height: 140,
                        fit: BoxFit.contain,
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await ImagePicker().pickImage(
                        source: ImageSource.gallery,
                        maxWidth: 1200,
                        imageQuality: 90,
                      );
                      if (picked == null) return;
                      final ext = p.extension(picked.path).toLowerCase();
                      if (ext != '.png' && ext != '.jpg' && ext != '.jpeg') {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Format gambar harus PNG atau JPG/JPEG.',
                              ),
                            ),
                          );
                        }
                        return;
                      }
                      final dir = await getApplicationDocumentsDirectory();
                      final targetDir = Directory(p.join(dir.path, 'qris_assets'));
                      if (!targetDir.existsSync()) {
                        targetDir.createSync(recursive: true);
                      }
                      final dest = p.join(
                        targetDir.path,
                        'qris_${DateTime.now().millisecondsSinceEpoch}$ext',
                      );
                      await File(picked.path).copy(dest);
                      setState(() => imagePath = dest);
                    },
                    icon: const Icon(Icons.upload_file),
                    label: Text(
                      imagePath == null
                          ? 'Upload Gambar QRIS (PNG/JPG)'
                          : 'Ganti Gambar QRIS',
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('QRIS Utama'),
                    value: isDefault,
                    onChanged: (v) => setState(() => isDefault = v),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Status Aktif'),
                    value: isActive,
                    onChanged: (v) => setState(() => isActive = v),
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
                  await ref
                      .read(paymentSettingsRepositoryProvider)
                      .saveQrisConfig(
                        actor: actor,
                        id: existing?.id,
                        merchantName: merchantCtrl.text,
                        ownerName: ownerCtrl.text,
                        imagePath: imagePath,
                        description: descCtrl.text,
                        isDefault: isDefault,
                        isActive: isActive,
                      );
                  onChanged();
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
