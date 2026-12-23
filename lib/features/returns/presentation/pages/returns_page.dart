import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:retail_pos/features/inventory/presentation/providers/inventory_provider.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/pos/presentation/providers/pos_provider.dart';
import 'package:retail_pos/features/products/presentation/providers/products_provider.dart';
import 'package:retail_pos/features/returns/domain/entities/return_entities.dart';
import 'package:retail_pos/features/returns/presentation/providers/returns_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class ReturnsPage extends ConsumerWidget {
  const ReturnsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final returnsAsync = ref.watch(returnsListProvider);
    final actor = ref.watch(authProvider).currentUser;
    final canReturn =
        PermissionGuard.hasPermission(actor, PermissionCode.returnsManage);
    final canVoid = PermissionGuard.hasPermission(actor, PermissionCode.posVoid);

    return Scaffold(
      appBar: AppBar(title: const Text('Retur & Void Transaksi')),
      floatingActionButton: (canReturn || canVoid)
          ? FloatingActionButton.extended(
              onPressed: () => _pickSaleForAction(context, ref, canReturn, canVoid),
              icon: const Icon(Icons.assignment_return_outlined),
              label: const Text('Proses Retur / Void'),
            )
          : null,
      body: returnsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(returnsListProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.assignment_return_outlined,
              title: 'Belum ada transaksi retur',
              subtitle:
                  'Pilih transaksi penjualan selesai untuk memproses retur barang atau void.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final r = items[idx];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.assignment_return_outlined),
                  ),
                  title: Text('${r.returnNumber} (${r.invoiceNumber})'),
                  subtitle: Text(
                    'Alasan: ${r.reason}\n${DateTimeHelper.formatDateTime(r.returnedAt)}',
                  ),
                  isThreeLine: true,
                  trailing: Text(
                    CurrencyFormatter.formatIdr(r.refundAmount),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _pickSaleForAction(
    BuildContext context,
    WidgetRef ref,
    bool canReturn,
    bool canVoid,
  ) async {
    final sales = await ref
        .read(posRepositoryProvider)
        .getRecentCompletedSales(limit: 30);
    if (!context.mounted) return;

    if (sales.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada transaksi selesai.')),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: sales.length,
        itemBuilder: (_, idx) {
          final s = sales[idx];
          return Card(
            child: ListTile(
              title: Text(s.invoiceNumber),
              subtitle: Text(
                '${CurrencyFormatter.formatIdr(s.totalAmount)} • ${DateTimeHelper.formatDateTime(s.completedAt ?? s.createdAt)}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (canReturn)
                    TextButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _showReturnDialog(context, ref, s);
                      },
                      child: const Text('Retur'),
                    ),
                  if (canVoid)
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _showVoidDialog(context, ref, s);
                      },
                      child: const Text('Void'),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showReturnDialog(
    BuildContext context,
    WidgetRef ref,
    SaleEntity sale,
  ) async {
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    final returnable = await ref
        .read(returnRepositoryProvider)
        .getReturnableItemsForSale(sale.id);
    if (!context.mounted) return;

    final activeItems = returnable.where((r) => r.remainingQty > 0).toList();
    if (activeItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Semua item pada invoice ini sudah diretur.')),
      );
      return;
    }

    final qtyByItem = <String, double>{
      for (final i in activeItems) i.saleItemId: 0,
    };
    final condByItem = <String, String>{
      for (final i in activeItems) i.saleItemId: 'good',
    };
    final reasonCtrl = TextEditingController();
    var refundMethod = 'cash';
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Retur ${sale.invoiceNumber}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...activeItems.map((item) {
                      final curQty = qtyByItem[item.saleItemId] ?? 0;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item.productName} (Maks: ${item.remainingQty})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.remove_circle_outline,
                                        ),
                                        onPressed: curQty > 0
                                            ? () => setState(
                                                  () => qtyByItem[
                                                          item.saleItemId] =
                                                      (curQty - 1)
                                                          .clamp(0, item.remainingQty),
                                                )
                                            : null,
                                      ),
                                      Text('${curQty.toInt()}'),
                                      IconButton(
                                        icon:
                                            const Icon(Icons.add_circle_outline),
                                        onPressed: curQty < item.remainingQty
                                            ? () => setState(
                                                  () => qtyByItem[
                                                          item.saleItemId] =
                                                      (curQty + 1)
                                                          .clamp(0, item.remainingQty),
                                                )
                                            : null,
                                      ),
                                    ],
                                  ),
                                  DropdownButton<String>(
                                    value: condByItem[item.saleItemId],
                                    items: const [
                                      DropdownMenuItem(
                                        value: 'good',
                                        child: Text('Baik (Restock)'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'damaged',
                                        child: Text('Rusak'),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(
                                          () =>
                                              condByItem[item.saleItemId] = v,
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: refundMethod,
                      decoration: const InputDecoration(
                        labelText: 'Metode Pengembalian Dana',
                      ),
                      items: const [
                        DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                        DropdownMenuItem(
                          value: 'transfer',
                          child: Text('Transfer'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => refundMethod = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: reasonCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Alasan Retur *'),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Wajib diisi'
                          : null,
                    ),
                  ],
                ),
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
                final inputs = <ReturnItemInput>[];
                for (final item in activeItems) {
                  final q = qtyByItem[item.saleItemId] ?? 0;
                  if (q > 0) {
                    inputs.add(
                      ReturnItemInput(
                        saleItemId: item.saleItemId,
                        productId: item.productId,
                        variantId: item.variantId,
                        qty: q,
                        condition: condByItem[item.saleItemId] ?? 'good',
                        refundAmount: (item.unitRefundAmount * q).round(),
                      ),
                    );
                  }
                }
                if (inputs.isEmpty) return;

                try {
                  await ref.read(returnRepositoryProvider).createReturn(
                        actor: actor,
                        saleId: sale.id,
                        items: inputs,
                        reason: reasonCtrl.text,
                        refundMethod: refundMethod,
                      );
                  ref.invalidate(returnsListProvider);
                  ref.invalidate(productsListProvider);
                  ref.invalidate(stockMovementsProvider);
                  ref.invalidate(dashboardSummaryProvider);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } on AppFailure catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(e.message)),
                    );
                  }
                }
              },
              child: const Text('Proses Retur'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showVoidDialog(
    BuildContext context,
    WidgetRef ref,
    SaleEntity sale,
  ) async {
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    final reasonCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Void ${sale.invoiceNumber}'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Void akan membatalkan transaksi secara permanen (reversal) dan mengembalikan seluruh stok.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'Alasan Void *'),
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
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(returnRepositoryProvider).voidSale(
                      actor: actor,
                      saleId: sale.id,
                      reason: reasonCtrl.text,
                    );
                ref.invalidate(productsListProvider);
                ref.invalidate(stockMovementsProvider);
                ref.invalidate(dashboardSummaryProvider);
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${sale.invoiceNumber} berhasil di-void.'),
                    ),
                  );
                }
              } on AppFailure catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.message)),
                  );
                }
              }
            },
            child: const Text('Void Transaksi'),
          ),
        ],
      ),
    );
  }
}
