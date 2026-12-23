import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/customers/presentation/providers/partners_providers.dart';
import 'package:retail_pos/features/inventory/presentation/providers/inventory_provider.dart';
import 'package:retail_pos/features/products/presentation/providers/products_provider.dart';
import 'package:retail_pos/features/purchases/domain/entities/purchase_entities.dart';
import 'package:retail_pos/features/purchases/presentation/providers/purchases_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class PurchasesPage extends ConsumerWidget {
  const PurchasesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final purchasesAsync = ref.watch(purchasesListProvider);
    final actor = ref.watch(authProvider).currentUser;
    final canManage =
        PermissionGuard.hasPermission(actor, PermissionCode.purchasesManage);

    return Scaffold(
      appBar: AppBar(title: const Text('Pembelian (Stok Masuk)')),
      floatingActionButton: (canManage && actor != null)
          ? FloatingActionButton.extended(
              onPressed: () => _showCreatePurchaseDialog(context, ref),
              icon: const Icon(Icons.add_shopping_cart),
              label: const Text('Catat Pembelian'),
            )
          : null,
      body: purchasesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(purchasesListProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.shopping_bag_outlined,
              title: 'Belum ada transaksi pembelian',
              subtitle:
                  'Catat pembelian dari supplier untuk menambah stok & memperbarui HPP otomatis.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final p = items[idx];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.inventory_outlined),
                  ),
                  title: Text('${p.purchaseNumber} • ${p.supplierName}'),
                  subtitle: Text(
                    '${DateTimeHelper.formatDateTime(p.purchasedAt)} • ${p.items.length} item',
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        CurrencyFormatter.formatIdr(p.totalAmount),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        p.status.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          color:
                              p.status == 'paid' ? Colors.green : Colors.orange,
                        ),
                      ),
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

  Future<void> _showCreatePurchaseDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    final suppliers = await ref.read(supplierRepositoryProvider).search();
    final products =
        await ref.read(productRepositoryProvider).search(limit: 200);
    if (!context.mounted) return;

    if (suppliers.isEmpty || products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pastikan minimal 1 Supplier dan 1 Produk sudah terdaftar.',
          ),
        ),
      );
      return;
    }

    var selectedSupplierId = suppliers.first.id;
    var selectedProduct = products.first;
    final qtyCtrl = TextEditingController(text: '1');
    final buyPriceCtrl = TextEditingController(text: '${selectedProduct.costPrice}');
    final discountCtrl = TextEditingController(text: '0');
    final paidCtrl = TextEditingController(text: '0');
    final notesCtrl = TextEditingController();
    final draftItems = <PurchaseItemInput>[];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final subtotal = draftItems.fold<int>(0, (s, i) => s + i.lineTotal);
          final disc = int.tryParse(discountCtrl.text) ?? 0;
          final total = (subtotal - disc).clamp(0, subtotal);

          return AlertDialog(
            title: const Text('Catat Pembelian Baru'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedSupplierId,
                      decoration: const InputDecoration(labelText: 'Supplier'),
                      items: suppliers
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text(s.name),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => selectedSupplierId = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedProduct.id,
                      decoration: const InputDecoration(labelText: 'Produk'),
                      items: products
                          .map(
                            (p) => DropdownMenuItem(
                              value: p.id,
                              child: Text('${p.name} (${p.sku})'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          final found = products.firstWhere((p) => p.id == v);
                          setState(() {
                            selectedProduct = found;
                            buyPriceCtrl.text = '${found.costPrice}';
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: qtyCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(labelText: 'Qty'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: buyPriceCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Harga Beli Satuan (Rp)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          onPressed: () {
                            final qty = double.tryParse(qtyCtrl.text) ?? 0;
                            final price = int.tryParse(buyPriceCtrl.text) ?? 0;
                            if (qty <= 0) return;
                            setState(() {
                              draftItems.add(
                                PurchaseItemInput(
                                  productId: selectedProduct.id,
                                  productName: selectedProduct.name,
                                  sku: selectedProduct.sku,
                                  qty: qty,
                                  buyPrice: price,
                                ),
                              );
                              final nextSub = draftItems.fold<int>(
                                0,
                                (s, i) => s + i.lineTotal,
                              );
                              paidCtrl.text = '$nextSub';
                            });
                          },
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...draftItems.asMap().entries.map((e) {
                      final item = e.value;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(item.productName),
                        subtitle: Text(
                          '${item.qty} x ${CurrencyFormatter.formatIdr(item.buyPrice)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(CurrencyFormatter.formatIdr(item.lineTotal)),
                            IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () =>
                                  setState(() => draftItems.removeAt(e.key)),
                            ),
                          ],
                        ),
                      );
                    }),
                    const Divider(),
                    Text(
                      'Total Pembelian: ${CurrencyFormatter.formatIdr(total)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: discountCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Diskon (Rp)',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: paidCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Dibayar (Rp)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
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
                onPressed: draftItems.isEmpty
                    ? null
                    : () async {
                        try {
                          await ref
                              .read(purchaseRepositoryProvider)
                              .createPurchase(
                                actor: actor,
                                supplierId: selectedSupplierId,
                                items: draftItems,
                                discountAmount:
                                    int.tryParse(discountCtrl.text) ?? 0,
                                paidAmount: int.tryParse(paidCtrl.text) ?? 0,
                                notes: notesCtrl.text,
                              );
                          ref.invalidate(purchasesListProvider);
                          ref.invalidate(productsListProvider);
                          ref.invalidate(stockMovementsProvider);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        } on AppFailure catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(e.message)),
                            );
                          }
                        }
                      },
                child: const Text('Simpan Pembelian'),
              ),
            ],
          );
        },
      ),
    );
  }
}
