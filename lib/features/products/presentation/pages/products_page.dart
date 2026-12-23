import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/categories/presentation/providers/master_taxonomy_providers.dart';
import 'package:retail_pos/features/products/domain/entities/product_entity.dart';
import 'package:retail_pos/features/products/presentation/pages/product_form_page.dart';
import 'package:retail_pos/features/products/presentation/providers/products_provider.dart';
import 'package:retail_pos/features/products/presentation/widgets/barcode_scanner_sheet.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({super.key});

  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanAndFind() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (code == null || code.isEmpty || !mounted) return;

    final product =
        await ref.read(productRepositoryProvider).findByBarcode(code);
    if (!mounted) return;

    if (product != null) {
      _searchCtrl.text = code;
      ref.read(productSearchQueryProvider.notifier).state = code;
    } else {
      final actor = ref.read(authProvider).currentUser;
      final canManage =
          PermissionGuard.hasPermission(actor, PermissionCode.productsManage);
      if (!canManage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Barcode "$code" tidak ditemukan.')),
        );
        return;
      }
      final createNew = await showConfirmDialog(
        context: context,
        title: 'Barcode Tidak Ditemukan',
        message:
            'Barcode "$code" belum terdaftar. Tambahkan sebagai produk baru?',
        confirmLabel: 'Tambah Produk',
      );
      if (createNew && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ProductFormPage(initialBarcode: code),
          ),
        );
        ref.invalidate(productsListProvider);
      }
    }
  }

  Future<void> _importFile() async {
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'xlsx'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;

    final file = picked.files.first;
    final bytes = file.bytes ??
        (file.path != null ? await File(file.path!).readAsBytes() : null);
    if (bytes == null) return;

    try {
      final service = ref.read(productImportExportProvider);
      final ext = (file.extension ?? '').toLowerCase();
      final inputs = ext == 'csv'
          ? service.parseCsvBytes(bytes)
          : service.parseExcelBytes(bytes);

      final count = await ref
          .read(productRepositoryProvider)
          .importProducts(actor: actor, items: inputs);
      ref.invalidate(productsListProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Berhasil mengimpor $count produk.')),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal impor file: $e')),
        );
      }
    }
  }

  Future<void> _exportExcel() async {
    try {
      final products =
          await ref.read(productRepositoryProvider).getAllForExport();
      final bytes =
          ref.read(productImportExportProvider).exportToExcelBytes(products);
      final dir = await getApplicationDocumentsDirectory();
      final fileName =
          'produk_retail_pos_${DateTime.now().millisecondsSinceEpoch}.xlsx';
      final outPath = p.join(dir.path, fileName);
      await File(outPath).writeAsBytes(bytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export Excel berhasil: $outPath')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal export Excel: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsListProvider);
    final categoriesAsync = ref.watch(categoriesListProvider);
    final selectedCatId = ref.watch(productCategoryFilterProvider);
    final actor = ref.watch(authProvider).currentUser;
    final canManage =
        PermissionGuard.hasPermission(actor, PermissionCode.productsManage);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Produk'),
        actions: [
          IconButton(
            tooltip: 'Scan Barcode',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scanAndFind,
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'categories':
                  context.push('/categories');
                case 'units':
                  context.push('/units');
                case 'import':
                  _importFile();
                case 'export':
                  _exportExcel();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'categories',
                child: Text('Kelola Kategori'),
              ),
              const PopupMenuItem(
                value: 'units',
                child: Text('Kelola Satuan'),
              ),
              if (canManage)
                const PopupMenuItem(
                  value: 'import',
                  child: Text('Import CSV / Excel'),
                ),
              const PopupMenuItem(
                value: 'export',
                child: Text('Export Excel'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ProductFormPage()),
                );
                ref.invalidate(productsListProvider);
              },
              icon: const Icon(Icons.add),
              label: const Text('Produk Baru'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Cari nama, SKU, atau barcode...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          ref.read(productSearchQueryProvider.notifier).state =
                              '';
                        },
                      )
                    : null,
              ),
              onChanged: (val) =>
                  ref.read(productSearchQueryProvider.notifier).state = val,
            ),
          ),
          categoriesAsync.maybeWhen(
            data: (cats) => cats.isEmpty
                ? const SizedBox.shrink()
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Semua'),
                            selected: selectedCatId == null,
                            onSelected: (_) => ref
                                .read(productCategoryFilterProvider.notifier)
                                .state = null,
                          ),
                        ),
                        ...cats.map(
                          (c) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(c.name),
                              selected: selectedCatId == c.id,
                              onSelected: (_) => ref
                                  .read(productCategoryFilterProvider.notifier)
                                  .state = c.id,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
            orElse: () => const SizedBox.shrink(),
          ),
          Expanded(
            child: productsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(productsListProvider),
              ),
              data: (products) {
                if (products.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.inventory_2_outlined,
                    title: 'Belum ada produk',
                    subtitle:
                        'Tambahkan produk baru atau import dari CSV/Excel.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: products.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _ProductTile(
                    product: products[index],
                    canManage: canManage,
                    onTap: canManage
                        ? () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    ProductFormPage(product: products[index]),
                              ),
                            );
                            ref.invalidate(productsListProvider);
                          }
                        : null,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    required this.canManage,
    this.onTap,
  });

  final ProductEntity product;
  final bool canManage;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: product.imagePath != null &&
                File(product.imagePath!).existsSync()
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(product.imagePath!),
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                ),
              )
            : CircleAvatar(
                child: Icon(
                  product.isActive
                      ? Icons.inventory_2_outlined
                      : Icons.block_outlined,
                ),
              ),
        title: Text(
          product.name,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            decoration: product.isActive ? null : TextDecoration.lineThrough,
          ),
        ),
        subtitle: Text(
          'SKU: ${product.sku}'
          '${product.categoryName != null ? ' • ${product.categoryName}' : ''}'
          '\nStok: ${CurrencyFormatter.formatNumber(product.stockQty)}'
          '${product.unitCode != null ? ' ${product.unitCode}' : ''}',
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              CurrencyFormatter.formatIdr(product.sellPrice),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            if (product.isOutOfStock)
              Text(
                'Habis',
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              )
            else if (product.isLowStock)
              const Text(
                'Stok Menipis',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.orange,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
