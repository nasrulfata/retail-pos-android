import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/categories/presentation/providers/master_taxonomy_providers.dart';
import 'package:retail_pos/features/products/domain/entities/product_entity.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';
import 'package:retail_pos/features/products/presentation/providers/products_provider.dart';
import 'package:retail_pos/features/products/presentation/widgets/barcode_scanner_sheet.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class ProductFormPage extends ConsumerStatefulWidget {
  const ProductFormPage({
    super.key,
    this.product,
    this.initialBarcode,
  });

  final ProductEntity? product;
  final String? initialBarcode;

  @override
  ConsumerState<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends ConsumerState<ProductFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _skuCtrl;
  late final TextEditingController _barcodeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _costCtrl;
  late final TextEditingController _sellCtrl;
  late final TextEditingController _wholesaleCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _minStockCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _extraBarcodeCtrl;

  String? _categoryId;
  String? _unitId;
  String? _imagePath;
  bool _isActive = true;
  bool _isSaving = false;
  late List<String> _extraBarcodes;
  late List<_VariantDraft> _variants;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _skuCtrl = TextEditingController(text: p?.sku ?? '');
    _barcodeCtrl =
        TextEditingController(text: p?.barcode ?? widget.initialBarcode ?? '');
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _costCtrl = TextEditingController(text: '${p?.costPrice ?? 0}');
    _sellCtrl = TextEditingController(text: '${p?.sellPrice ?? 0}');
    _wholesaleCtrl = TextEditingController(text: '${p?.wholesalePrice ?? 0}');
    _stockCtrl = TextEditingController(text: '${p?.stockQty ?? 0}');
    _minStockCtrl = TextEditingController(text: '${p?.minStock ?? 5}');
    _descCtrl = TextEditingController(text: p?.description ?? '');
    _extraBarcodeCtrl = TextEditingController();

    _categoryId = p?.categoryId;
    _unitId = p?.unitId;
    _imagePath = p?.imagePath;
    _isActive = p?.isActive ?? true;
    _extraBarcodes = p?.extraBarcodes
            .where((b) => !b.isPrimary)
            .map((b) => b.barcode)
            .toList() ??
        [];
    _variants = p?.variants
            .map(
              (v) => _VariantDraft(
                id: v.id,
                sku: v.sku,
                barcode: v.barcode ?? '',
                name: v.name,
                costPrice: v.costPrice,
                sellPrice: v.sellPrice,
                stockQty: v.stockQty,
              ),
            )
            .toList() ??
        [];
  }

  @override
  void dispose() {
    _skuCtrl.dispose();
    _barcodeCtrl.dispose();
    _nameCtrl.dispose();
    _costCtrl.dispose();
    _sellCtrl.dispose();
    _wholesaleCtrl.dispose();
    _stockCtrl.dispose();
    _minStockCtrl.dispose();
    _descCtrl.dispose();
    _extraBarcodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (picked == null) return;

    final appDir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory(p.join(appDir.path, 'product_images'));
    if (!imagesDir.existsSync()) {
      imagesDir.createSync(recursive: true);
    }
    final destPath = p.join(
      imagesDir.path,
      'prod_${DateTime.now().millisecondsSinceEpoch}${p.extension(picked.path)}',
    );
    await File(picked.path).copy(destPath);
    setState(() => _imagePath = destPath);
  }

  Future<void> _scanPrimaryBarcode() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (code != null && code.isNotEmpty) {
      setState(() => _barcodeCtrl.text = code);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    setState(() => _isSaving = true);
    try {
      final input = ProductInput(
        sku: _skuCtrl.text,
        barcode: _barcodeCtrl.text,
        name: _nameCtrl.text,
        categoryId: _categoryId,
        unitId: _unitId,
        costPrice: int.tryParse(_costCtrl.text) ?? 0,
        sellPrice: int.tryParse(_sellCtrl.text) ?? 0,
        wholesalePrice: int.tryParse(_wholesaleCtrl.text) ?? 0,
        stockQty: double.tryParse(_stockCtrl.text) ?? 0,
        minStock: double.tryParse(_minStockCtrl.text) ?? 0,
        description: _descCtrl.text,
        imagePath: _imagePath,
        isActive: _isActive,
        extraBarcodes: _extraBarcodes,
        variants: _variants
            .map(
              (v) => ProductVariantInput(
                id: v.id,
                sku: v.sku,
                barcode: v.barcode.isEmpty ? null : v.barcode,
                name: v.name,
                costPrice: v.costPrice,
                sellPrice: v.sellPrice,
                stockQty: v.stockQty,
              ),
            )
            .toList(),
      );

      final repo = ref.read(productRepositoryProvider);
      if (widget.product == null) {
        await repo.create(actor: actor, input: input);
      } else {
        await repo.update(actor: actor, id: widget.product!.id, input: input);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteProduct() async {
    final existing = widget.product;
    final actor = ref.read(authProvider).currentUser;
    if (existing == null || actor == null) return;

    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Hapus Produk',
      message: 'Hapus "${existing.name}"? Transaksi lama tetap aman.',
      confirmLabel: 'Hapus',
      isDestructive: true,
    );
    if (!confirmed) return;

    await ref
        .read(productRepositoryProvider)
        .delete(actor: actor, id: existing.id);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _addVariantDialog() async {
    final skuCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final costCtrl = TextEditingController(text: _costCtrl.text);
    final sellCtrl = TextEditingController(text: _sellCtrl.text);
    final stockCtrl = TextEditingController(text: '0');
    final key = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Varian Produk'),
        content: SingleChildScrollView(
          child: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Varian (misal: Ukuran L)',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: skuCtrl,
                  decoration: const InputDecoration(labelText: 'SKU Varian'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: costCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Harga Modal'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: sellCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Harga Jual'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: stockCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Stok Awal'),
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
            onPressed: () {
              if (!key.currentState!.validate()) return;
              setState(() {
                _variants.add(
                  _VariantDraft(
                    sku: skuCtrl.text.trim().toUpperCase(),
                    barcode: '',
                    name: nameCtrl.text.trim(),
                    costPrice: int.tryParse(costCtrl.text) ?? 0,
                    sellPrice: int.tryParse(sellCtrl.text) ?? 0,
                    stockQty: double.tryParse(stockCtrl.text) ?? 0,
                  ),
                );
              });
              Navigator.of(ctx).pop();
            },
            child: const Text('Tambah'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesListProvider);
    final unitsAsync = ref.watch(unitsListProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? 'Produk Baru' : 'Edit Produk'),
        actions: [
          if (widget.product != null)
            IconButton(
              tooltip: 'Hapus Produk',
              icon: const Icon(Icons.delete_outline),
              onPressed: _deleteProduct,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: _pickImage,
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: _imagePath != null && File(_imagePath!).existsSync()
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(_imagePath!),
                              fit: BoxFit.cover,
                            ),
                          )
                        : const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined),
                              SizedBox(height: 4),
                              Text('Foto', style: TextStyle(fontSize: 11)),
                            ],
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _skuCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(labelText: 'SKU *'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'SKU wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _barcodeCtrl,
                        decoration: InputDecoration(
                          labelText: 'Barcode Utama',
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.qr_code_scanner),
                            onPressed: _scanPrimaryBarcode,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Nama Produk *'),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Nama produk wajib diisi'
                  : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: categoriesAsync.when(
                    data: (cats) => DropdownButtonFormField<String?>(
                      initialValue: cats.any((c) => c.id == _categoryId)
                          ? _categoryId
                          : null,
                      decoration: const InputDecoration(labelText: 'Kategori'),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('- Tanpa Kategori -'),
                        ),
                        ...cats.map(
                          (c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(c.name),
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(() => _categoryId = v),
                    ),
                    loading: () => const LinearProgressIndicator(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: unitsAsync.when(
                    data: (units) => DropdownButtonFormField<String?>(
                      initialValue:
                          units.any((u) => u.id == _unitId) ? _unitId : null,
                      decoration: const InputDecoration(labelText: 'Satuan'),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('- Pilih Satuan -'),
                        ),
                        ...units.map(
                          (u) => DropdownMenuItem(
                            value: u.id,
                            child: Text('${u.code} (${u.name})'),
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(() => _unitId = v),
                    ),
                    loading: () => const LinearProgressIndicator(),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _costCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Harga Modal (Rp)',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _sellCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Harga Jual (Rp) *',
                    ),
                    validator: (v) =>
                        (v == null || v.isEmpty) ? 'Wajib diisi' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _wholesaleCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Harga Grosir (Rp)',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _stockCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Stok'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _minStockCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Stok Min'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Deskripsi'),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              title: const Text('Produk Aktif (Bisa Dijual)'),
              value: _isActive,
              onChanged: (v) => setState(() => _isActive = v),
            ),
            const Divider(),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _extraBarcodeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tambah Multi-Barcode',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: () {
                    final code = _extraBarcodeCtrl.text.trim();
                    if (code.isNotEmpty && !_extraBarcodes.contains(code)) {
                      setState(() {
                        _extraBarcodes.add(code);
                        _extraBarcodeCtrl.clear();
                      });
                    }
                  },
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (_extraBarcodes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _extraBarcodes
                    .map(
                      (b) => Chip(
                        label: Text(b),
                        onDeleted: () =>
                            setState(() => _extraBarcodes.remove(b)),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Varian Produk (${_variants.length})',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                TextButton.icon(
                  onPressed: _addVariantDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('Tambah Varian'),
                ),
              ],
            ),
            ..._variants.asMap().entries.map((entry) {
              final idx = entry.key;
              final v = entry.value;
              return Card(
                child: ListTile(
                  dense: true,
                  title: Text('${v.name} (${v.sku})'),
                  subtitle: Text(
                    'Jual: Rp ${v.sellPrice} • Stok: ${v.stockQty}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _variants.removeAt(idx)),
                  ),
                ),
              );
            }),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Simpan Produk'),
            ),
          ],
        ),
      ),
    );
  }
}

class _VariantDraft {
  _VariantDraft({
    this.id,
    required this.sku,
    required this.barcode,
    required this.name,
    required this.costPrice,
    required this.sellPrice,
    required this.stockQty,
  });

  final String? id;
  final String sku;
  final String barcode;
  final String name;
  final int costPrice;
  final int sellPrice;
  final double stockQty;
}
