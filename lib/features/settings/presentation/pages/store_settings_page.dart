import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  final _headerCtrl = TextEditingController();
  final _footerCtrl = TextEditingController();
  final _taxCtrl = TextEditingController();
  final _autoLockCtrl = TextEditingController();
  final _bankCtrl = TextEditingController();
  final _qrisCtrl = TextEditingController();

  bool _allowNegativeStock = false;
  bool _autoBackup = false;
  bool _initialized = false;
  bool _saving = false;

  @override
  void dispose() {
    _storeNameCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _headerCtrl.dispose();
    _footerCtrl.dispose();
    _taxCtrl.dispose();
    _autoLockCtrl.dispose();
    _bankCtrl.dispose();
    _qrisCtrl.dispose();
    super.dispose();
  }

  void _populate(StoreSettingsEntity s) {
    if (_initialized) return;
    _storeNameCtrl.text = s.storeName;
    _addressCtrl.text = s.address;
    _phoneCtrl.text = s.phone;
    _headerCtrl.text = s.receiptHeader;
    _footerCtrl.text = s.receiptFooter;
    _taxCtrl.text = '${s.taxPercent}';
    _autoLockCtrl.text = '${s.autoLockMinutes}';
    _bankCtrl.text = s.bankAccountInfo;
    _qrisCtrl.text = s.qrisLabel;
    _allowNegativeStock = s.allowNegativeStock;
    _autoBackup = s.autoBackupEnabled;
    _initialized = true;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    setState(() => _saving = true);
    try {
      await ref.read(settingsRepositoryProvider).updateSettings(
            actor: actor,
            settings: StoreSettingsEntity(
              storeName: _storeNameCtrl.text,
              address: _addressCtrl.text,
              phone: _phoneCtrl.text,
              receiptHeader: _headerCtrl.text,
              receiptFooter: _footerCtrl.text,
              taxPercent: int.tryParse(_taxCtrl.text) ?? 0,
              allowNegativeStock: _allowNegativeStock,
              autoLockMinutes: int.tryParse(_autoLockCtrl.text) ?? 15,
              bankAccountInfo: _bankCtrl.text,
              qrisLabel: _qrisCtrl.text,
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
                  'Profil Toko & Struk',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _storeNameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Toko *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _addressCtrl,
                  decoration: const InputDecoration(labelText: 'Alamat Toko'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'No. Telepon'),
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
                  'Pembayaran, Pajak & Keamanan',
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
                const SizedBox(height: 10),
                TextFormField(
                  controller: _bankCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Info Rekening Transfer (Opsional)',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _qrisCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Merchant QRIS Manual (Opsional)',
                  ),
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
