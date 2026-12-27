import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/settings/domain/entities/settings_entities.dart';
import 'package:retail_pos/features/settings/presentation/providers/settings_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class StoreSettingsPage extends ConsumerStatefulWidget {
  const StoreSettingsPage({super.key});

  @override
  ConsumerState<StoreSettingsPage> createState() => _StoreSettingsPageState();
}

class _StoreSettingsPageState extends ConsumerState<StoreSettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _storeNameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _headerCtrl = TextEditingController();
  final _footerCtrl = TextEditingController();
  final _taxCtrl = TextEditingController();
  final _autoLockCtrl = TextEditingController();
  final _bankNameCtrl = TextEditingController();
  final _bankHolderCtrl = TextEditingController();
  final _bankNumberCtrl = TextEditingController();
  final _qrisCtrl = TextEditingController();
  final _qrisNoteCtrl = TextEditingController();

  String? _logoPath;
  String? _qrisImagePath;
  bool _allowNegativeStock = false;
  bool _autoBackup = false;
  bool _initialized = false;
  bool _saving = false;

  @override
  void dispose() {
    _storeNameCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _headerCtrl.dispose();
    _footerCtrl.dispose();
    _taxCtrl.dispose();
    _autoLockCtrl.dispose();
    _bankNameCtrl.dispose();
    _bankHolderCtrl.dispose();
    _bankNumberCtrl.dispose();
    _qrisCtrl.dispose();
    _qrisNoteCtrl.dispose();
    super.dispose();
  }

  void _populate(StoreSettingsEntity s) {
    if (_initialized) return;
    _storeNameCtrl.text = s.storeName;
    _addressCtrl.text = s.address;
    _phoneCtrl.text = s.phone;
    _emailCtrl.text = s.email;
    _logoPath = s.logoPath;
    _headerCtrl.text = s.receiptHeader;
    _footerCtrl.text = s.receiptFooter;
    _taxCtrl.text = '${s.taxPercent}';
    _autoLockCtrl.text = '${s.autoLockMinutes}';
    _bankNameCtrl.text = s.bankName;
    _bankHolderCtrl.text = s.bankAccountHolder;
    _bankNumberCtrl.text =
        s.bankAccountNumber.isNotEmpty ? s.bankAccountNumber : s.bankAccountInfo;
    _qrisCtrl.text = s.qrisLabel;
    _qrisNoteCtrl.text = s.qrisNote;
    _qrisImagePath = s.qrisImagePath;
    _allowNegativeStock = s.allowNegativeStock;
    _autoBackup = s.autoBackupEnabled;
    _initialized = true;
  }

  Future<String?> _pickAndStoreImage(String prefix) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (picked == null) return null;
    final dir = await getApplicationDocumentsDirectory();
    final targetDir = Directory(p.join(dir.path, 'store_assets'));
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }
    final destPath = p.join(
      targetDir.path,
      '${prefix}_${DateTime.now().millisecondsSinceEpoch}${p.extension(picked.path)}',
    );
    await File(picked.path).copy(destPath);
    return destPath;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    setState(() => _saving = true);
    try {
      final combinedBank = [
        _bankNameCtrl.text.trim(),
        _bankNumberCtrl.text.trim(),
        _bankHolderCtrl.text.trim(),
      ].where((e) => e.isNotEmpty).join(' - ');

      await ref.read(settingsRepositoryProvider).updateSettings(
            actor: actor,
            settings: StoreSettingsEntity(
              storeName: _storeNameCtrl.text,
              address: _addressCtrl.text,
              phone: _phoneCtrl.text,
              email: _emailCtrl.text,
              logoPath: _logoPath,
              receiptHeader: _headerCtrl.text,
              receiptFooter: _footerCtrl.text,
              taxPercent: int.tryParse(_taxCtrl.text) ?? 0,
              allowNegativeStock: _allowNegativeStock,
              autoLockMinutes: int.tryParse(_autoLockCtrl.text) ?? 15,
              bankAccountInfo: combinedBank,
              bankName: _bankNameCtrl.text,
              bankAccountHolder: _bankHolderCtrl.text,
              bankAccountNumber: _bankNumberCtrl.text,
              qrisLabel: _qrisCtrl.text,
              qrisNote: _qrisNoteCtrl.text,
              qrisImagePath: _qrisImagePath,
              autoBackupEnabled: _autoBackup,
            ),
          );
      ref.invalidate(storeSettingsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pengaturan toko berhasil disimpan.')),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(storeSettingsProvider);
    final actor = ref.watch(authProvider).currentUser;
    final isOwner = actor?.roleCode == RoleCode.owner;

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan Toko & Pembayaran')),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(message: err.toString()),
        data: (settings) {
          _populate(settings);
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Profil Toko, Logo & Struk',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () async {
                        final path = await _pickAndStoreImage('logo');
                        if (path != null) setState(() => _logoPath = path);
                      },
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: _logoPath != null &&
                                _logoPath!.isNotEmpty &&
                                File(_logoPath!).existsSync()
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(
                                  File(_logoPath!),
                                  fit: BoxFit.cover,
                                ),
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.storefront_outlined),
                                  Text('Logo', style: TextStyle(fontSize: 11)),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _storeNameCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Nama Toko *'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Wajib diisi'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _addressCtrl,
                  decoration: const InputDecoration(labelText: 'Alamat Lengkap'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration:
                            const InputDecoration(labelText: 'No. Telepon'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration:
                            const InputDecoration(labelText: 'Email / Kontak'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _headerCtrl,
                  decoration: const InputDecoration(labelText: 'Header Struk'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _footerCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Footer Struk'),
                ),
                const SizedBox(height: 16),
                Text(
                  'Pengaturan Pembayaran (Transfer & QRIS)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _bankNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Bank (misal: BCA / Mandiri)',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _bankHolderCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nama Pemilik Rekening',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _bankNumberCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nomor Rekening',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _qrisCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Merchant QRIS Manual',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _qrisNoteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan Pembayaran QRIS (Opsional)',
                  ),
                ),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.qr_code_2),
                  title: const Text('Gambar QRIS Toko (Opsional)'),
                  subtitle: Text(
                    (_qrisImagePath != null && _qrisImagePath!.isNotEmpty)
                        ? p.basename(_qrisImagePath!)
                        : 'Belum dipilih',
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final path = await _pickAndStoreImage('qris');
                      if (path != null) setState(() => _qrisImagePath = path);
                    },
                    child: const Text('Pilih Gambar'),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('Kelola Metode, Bank & QRIS'),
                    subtitle: const Text(
                      'Aktifkan metode, multi rekening bank & upload QRIS',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/settings/payments'),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Pajak & Keamanan',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _taxCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration:
                            const InputDecoration(labelText: 'Pajak Default (%)'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _autoLockCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Auto-Lock (Menit)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text('Izinkan Stok Negatif saat POS'),
                  subtitle: const Text('Hanya Owner yang dapat mengubah ini'),
                  value: _allowNegativeStock,
                  onChanged: isOwner
                      ? (v) => setState(() => _allowNegativeStock = v)
                      : null,
                ),
                SwitchListTile(
                  title: const Text('Backup Otomatis Harian (Lokal)'),
                  value: _autoBackup,
                  onChanged: (v) => setState(() => _autoBackup = v),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Simpan Pengaturan'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
