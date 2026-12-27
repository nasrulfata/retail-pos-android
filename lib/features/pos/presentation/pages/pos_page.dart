import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/theme/app_theme.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/cash_shift/presentation/providers/cash_shift_provider.dart';
import 'package:retail_pos/features/customers/presentation/providers/partners_providers.dart';
import 'package:retail_pos/features/invoices/presentation/pages/invoice_preview_page.dart';
import 'package:retail_pos/features/invoices/presentation/providers/invoice_provider.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/pos/presentation/providers/pos_provider.dart';
import 'package:retail_pos/features/pos/presentation/widgets/payment_dialog.dart';
import 'package:retail_pos/features/printer/presentation/providers/printer_provider.dart';
import 'package:retail_pos/features/products/domain/entities/product_entity.dart';
import 'package:retail_pos/features/products/presentation/providers/products_provider.dart';
import 'package:retail_pos/features/products/presentation/widgets/barcode_scanner_sheet.dart';
import 'package:retail_pos/features/settings/presentation/providers/payment_settings_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class PosPage extends ConsumerStatefulWidget {
  const PosPage({super.key});

  @override
  ConsumerState<PosPage> createState() => _PosPageState();
}

class _PosPageState extends ConsumerState<PosPage> {
  final _searchCtrl = TextEditingController();
  int _mobileTabIndex = 0; // 0 = Katalog, 1 = Keranjang

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanBarcodeToCart() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (code == null || code.isEmpty || !mounted) return;

    final product =
        await ref.read(productRepositoryProvider).findByBarcode(code);
    if (!mounted) return;

    if (product == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Barcode "$code" tidak ditemukan.')),
      );
      return;
    }
    if (!product.isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Produk "${product.name}" sedang nonaktif.')),
      );
      return;
    }

    _onProductTapped(product);
  }

  void _onProductTapped(ProductEntity product) {
    if (product.variants.isNotEmpty) {
      showModalBottomSheet<void>(
        context: context,
        builder: (ctx) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Pilih Varian - ${product.name}',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            ...product.variants.where((v) => v.isActive).map(
                  (v) => ListTile(
                    title: Text(v.name),
                    subtitle: Text('SKU: ${v.sku} • Stok: ${v.stockQty}'),
                    trailing: Text(
                      CurrencyFormatter.formatIdr(v.sellPrice),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onTap: () {
                      ref
                          .read(posCartProvider.notifier)
                          .addProduct(product, variant: v);
                      Navigator.of(ctx).pop();
                    },
                  ),
                ),
          ],
        ),
      );
    } else {
      ref.read(posCartProvider.notifier).addProduct(product);
    }
  }

  Future<void> _checkout() async {
    final actor = ref.read(authProvider).currentUser;
    final activeShift = await ref.read(activeShiftProvider.future);
    if (!mounted) return;

    if (actor == null) return;
    if (activeShift == null || !activeShift.isOpen) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Buka shift kasir terlebih dahulu sebelum transaksi.'),
        ),
      );
      return;
    }

    final cart = ref.read(posCartProvider);
    if (cart.items.isEmpty || cart.isSubmitting) return;

    final payments = await showDialog<List<PaymentEntry>>(
      context: context,
      builder: (_) => PaymentDialog(grandTotal: cart.totals.grandTotal),
    );
    if (payments == null || payments.isEmpty || !mounted) return;

    try {
      final sale = await ref.read(posCartProvider.notifier).checkout(
            actor: actor,
            shiftId: activeShift.id,
            payments: payments,
          );
      ref.invalidate(invoiceHistoryProvider);
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Transaksi Berhasil'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Invoice: ${sale.invoiceNumber}'),
              Text('Total: ${CurrencyFormatter.formatIdr(sale.totalAmount)}'),
              Text('Dibayar: ${CurrencyFormatter.formatIdr(sale.paidAmount)}'),
              Text(
                'Kembalian: ${CurrencyFormatter.formatIdr(sale.changeAmount)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => InvoicePreviewPage(saleId: sale.id),
                  ),
                );
              },
              icon: const Icon(Icons.description_outlined),
              label: const Text('Lihat Invoice'),
            ),
            TextButton.icon(
              onPressed: () async {
                final showPaymentInfo = await ref
                    .read(paymentSettingsRepositoryProvider)
                    .getShowPaymentInfoOnReceipt();
                final paymentLines = <String>[];
                if (showPaymentInfo) {
                  for (final p in sale.payments) {
                    if (p.method == PaymentMethod.transfer) {
                      final banks =
                          await ref.read(activeBankAccountsProvider.future);
                      final bank = banks
                              .where((b) => b.id == p.bankAccountId)
                              .firstOrNull ??
                          banks.where((b) => b.isDefault).firstOrNull ??
                          banks.firstOrNull;
                      if (bank != null) {
                        paymentLines.add(
                          'Transfer: ${bank.bankName} ${bank.accountNumber}',
                        );
                        paymentLines.add('a.n. ${bank.accountHolder}');
                      }
                    } else if (p.method == PaymentMethod.qris) {
                      final qrisList =
                          await ref.read(activeQrisConfigsProvider.future);
                      final qris = qrisList
                              .where((q) => q.id == p.qrisConfigId)
                              .firstOrNull ??
                          qrisList.where((q) => q.isDefault).firstOrNull ??
                          qrisList.firstOrNull;
                      if (qris != null) {
                        paymentLines.add('QRIS: ${qris.merchantName}');
                      }
                    }
                  }
                }
                final res =
                    await ref.read(printServiceProvider).printSaleReceipt(
                          sale: sale,
                          cashierName: actor.fullName,
                          paymentInfoLines: paymentLines,
                        );
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text(
                        res.success
                            ? 'Struk dikirim ke printer.'
                            : 'Gagal cetak: ${res.errorMessage}',
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.print_outlined),
              label: const Text('Cetak Struk'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Selesai'),
            ),
          ],
        ),
      );
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  Future<void> _holdTransaction(String status) async {
    final actor = ref.read(authProvider).currentUser;
    final activeShift = await ref.read(activeShiftProvider.future);
    if (actor == null) return;

    try {
      await ref.read(posCartProvider.notifier).holdOrDraft(
            actor: actor,
            shiftId: activeShift?.id,
            status: status,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == 'held'
                  ? 'Transaksi ditahan (Hold).'
                  : 'Draft transaksi disimpan.',
            ),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  Future<void> _showRecentReceiptsSheet() async {
    final sales =
        await ref.read(posRepositoryProvider).getRecentCompletedSales(limit: 20);
    final actor = ref.read(authProvider).currentUser;
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => sales.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: EmptyStateView(
                icon: Icons.receipt_long_outlined,
                title: 'Belum ada transaksi selesai',
              ),
            )
          : ListView.builder(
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
                        TextButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    InvoicePreviewPage(saleId: s.id),
                              ),
                            );
                          },
                          child: const Text('Invoice'),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.print_outlined),
                          label: const Text('Reprint'),
                          onPressed: () async {
                            final res = await ref
                                .read(printServiceProvider)
                                .printSaleReceipt(
                                  sale: s,
                                  cashierName: actor?.fullName ?? 'Kasir',
                                );
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    res.success
                                        ? 'Reprint berhasil.'
                                        : 'Reprint gagal: ${res.errorMessage}',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _showHeldSalesSheet() async {
    final heldSales = await ref.read(heldSalesProvider.future);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => heldSales.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: EmptyStateView(
                icon: Icons.pause_circle_outline,
                title: 'Tidak ada transaksi Hold / Draft',
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: heldSales.length,
              itemBuilder: (_, idx) {
                final s = heldSales[idx];
                return Card(
                  child: ListTile(
                    title: Text(
                      '${s.status.toUpperCase()} • ${CurrencyFormatter.formatIdr(s.totalAmount)}',
                    ),
                    subtitle: Text(
                      '${s.items.length} item • ${DateTimeHelper.formatDateTime(s.createdAt)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () {
                            ref
                                .read(posCartProvider.notifier)
                                .resumeFromSale(s);
                            Navigator.of(ctx).pop();
                          },
                          child: const Text('Resume'),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            final actor = ref.read(authProvider).currentUser;
                            if (actor == null) return;
                            await ref
                                .read(posRepositoryProvider)
                                .deleteHeldOrDraft(actor: actor, saleId: s.id);
                            ref.invalidate(heldSalesProvider);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = AppBreakpoints.isTablet(context);
    final activeShiftAsync = ref.watch(activeShiftProvider);
    final cart = ref.watch(posCartProvider);
    final heldCount = ref.watch(heldSalesProvider).valueOrNull?.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kasir (POS)'),
        actions: [
          IconButton(
            tooltip: 'Scan Barcode',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scanBarcodeToCart,
          ),
          Badge(
            isLabelVisible: heldCount > 0,
            label: Text('$heldCount'),
            child: IconButton(
              tooltip: 'Transaksi Hold / Draft',
              icon: const Icon(Icons.pause_circle_outline),
              onPressed: _showHeldSalesSheet,
            ),
          ),
          IconButton(
            tooltip: 'Riwayat & Reprint Struk',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: _showRecentReceiptsSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          activeShiftAsync.maybeWhen(
            data: (shift) {
              if (shift != null && shift.isOpen) return const SizedBox.shrink();
              return MaterialBanner(
                backgroundColor:
                    Theme.of(context).colorScheme.errorContainer,
                content: const Text(
                  'Shift kasir belum dibuka. Buka shift untuk mulai transaksi.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => context.go('/shift'),
                    child: const Text('Buka Shift'),
                  ),
                ],
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),
          Expanded(
            child: isTablet
                ? Row(
                    children: [
                      Expanded(
                        flex: 6,
                        child: _buildCatalogPane(),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        flex: 4,
                        child: _buildCartPane(cart),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Expanded(
                        child: _mobileTabIndex == 0
                            ? _buildCatalogPane()
                            : _buildCartPane(cart),
                      ),
                      _MobileBottomSwitcher(
                        tabIndex: _mobileTabIndex,
                        cartQty: cart.totalQty,
                        grandTotal: cart.totals.grandTotal,
                        onSwitch: (idx) =>
                            setState(() => _mobileTabIndex = idx),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogPane() {
    final productsAsync = ref.watch(posCatalogProductsProvider);
    final isTablet = AppBreakpoints.isTablet(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Cari produk, SKU, atau barcode...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchCtrl.clear();
                        ref.read(posSearchQueryProvider.notifier).state = '';
                      },
                    )
                  : null,
            ),
            onChanged: (v) =>
                ref.read(posSearchQueryProvider.notifier).state = v,
          ),
        ),
        Expanded(
          child: productsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => ErrorStateView(message: err.toString()),
            data: (products) {
              if (products.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.inventory_2_outlined,
                  title: 'Produk tidak ditemukan',
                );
              }
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: isTablet ? 3 : 2,
                  childAspectRatio: isTablet ? 1.45 : 1.35,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: products.length,
                itemBuilder: (context, idx) {
                  final p = products[idx];
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _onProductTapped(p),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              p.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  CurrencyFormatter.formatIdr(p.sellPrice),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                                Text(
                                  'Stok: ${CurrencyFormatter.formatNumber(p.stockQty)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCartPane(PosCartState cart) {
    final actor = ref.watch(authProvider).currentUser;
    final canDiscount =
        PermissionGuard.hasPermission(actor, PermissionCode.posDiscount);
    final totals = cart.totals;

    return Column(
      children: [
        ListTile(
          dense: true,
          leading: const Icon(Icons.person_outline),
          title: Text('Pelanggan: ${cart.customerName}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _pickCustomer,
        ),
        const Divider(height: 1),
        Expanded(
          child: cart.items.isEmpty
              ? const EmptyStateView(
                  icon: Icons.shopping_cart_outlined,
                  title: 'Keranjang kosong',
                  subtitle: 'Tap produk atau scan barcode untuk menambah.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(8),
                  itemCount: cart.items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, idx) {
                    final item = cart.items[idx];
                    return ListTile(
                      dense: true,
                      title: Text(item.productName),
                      subtitle: Text(
                        '${CurrencyFormatter.formatIdr(item.sellPrice)} x ${CurrencyFormatter.formatNumber(item.qty)}'
                        '${item.discountAmount > 0 ? ' (-${CurrencyFormatter.formatIdr(item.discountAmount)})' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () => ref
                                .read(posCartProvider.notifier)
                                .updateQty(idx, item.qty - 1),
                          ),
                          Text('${item.qty.toInt()}'),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: () => ref
                                .read(posCartProvider.notifier)
                                .updateQty(idx, item.qty + 1),
                          ),
                          if (canDiscount)
                            IconButton(
                              tooltip: 'Diskon Item',
                              icon: const Icon(Icons.discount_outlined, size: 18),
                              onPressed: () => _editItemDiscount(idx, item),
                            ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              _SummaryRow('Subtotal', totals.subtotal),
              if (totals.itemDiscounts + totals.transactionDiscount > 0)
                _SummaryRow(
                  'Diskon',
                  -(totals.itemDiscounts + totals.transactionDiscount),
                ),
              if (totals.taxAmount > 0) _SummaryRow('Pajak', totals.taxAmount),
              if (totals.extraFee > 0)
                _SummaryRow('Biaya Tambahan', totals.extraFee),
              const SizedBox(height: 4),
              _SummaryRow('TOTAL', totals.grandTotal, isBold: true),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: cart.items.isEmpty
                          ? null
                          : () => _editTransactionAdjustments(canDiscount),
                      child: const Text('Diskon/Pajak'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed:
                        cart.items.isEmpty ? null : () => _holdTransaction('held'),
                    child: const Text('Hold'),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: cart.items.isEmpty
                        ? null
                        : () => _holdTransaction('draft'),
                    child: const Text('Draft'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed:
                      (cart.items.isEmpty || cart.isSubmitting) ? null : _checkout,
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(
                    cart.isSubmitting
                        ? 'Memproses...'
                        : 'Bayar (${CurrencyFormatter.formatIdr(totals.grandTotal)})',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickCustomer() async {
    final customers = await ref.read(customersListProvider.future);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => ListView.builder(
        itemCount: customers.length,
        itemBuilder: (_, idx) {
          final c = customers[idx];
          return ListTile(
            leading: Icon(c.isGeneral ? Icons.store : Icons.person),
            title: Text(c.name),
            subtitle: Text(c.code),
            onTap: () {
              ref
                  .read(posCartProvider.notifier)
                  .setCustomer(id: c.id, name: c.name);
              Navigator.of(ctx).pop();
            },
          );
        },
      ),
    );
  }

  Future<void> _editItemDiscount(int index, CartItem item) async {
    final ctrl = TextEditingController(text: '${item.discountAmount}');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Diskon - ${item.productName}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Nominal Diskon (Rp)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              ref
                  .read(posCartProvider.notifier)
                  .updateItemDiscount(index, int.tryParse(ctrl.text) ?? 0);
              Navigator.of(ctx).pop();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _editTransactionAdjustments(bool canDiscount) async {
    final cart = ref.read(posCartProvider);
    final discCtrl = TextEditingController(text: '${cart.transactionDiscount}');
    final taxCtrl = TextEditingController(text: '${cart.taxAmount}');
    final feeCtrl = TextEditingController(text: '${cart.extraFee}');
    final notesCtrl = TextEditingController(text: cart.notes);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Diskon, Pajak & Catatan'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (canDiscount) ...[
                TextField(
                  controller: discCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Diskon Transaksi (Rp)',
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: taxCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Pajak (Rp)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: feeCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Biaya Tambahan (Rp)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(labelText: 'Catatan'),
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
            onPressed: () {
              ref.read(posCartProvider.notifier).setAdjustments(
                    transactionDiscount:
                        canDiscount ? (int.tryParse(discCtrl.text) ?? 0) : 0,
                    taxAmount: int.tryParse(taxCtrl.text) ?? 0,
                    extraFee: int.tryParse(feeCtrl.text) ?? 0,
                    notes: notesCtrl.text,
                  );
              Navigator.of(ctx).pop();
            },
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.amount, {this.isBold = false});

  final String label;
  final int amount;
  final bool isBold;

  @override
  Widget build(BuildContext context) {
    final style = isBold
        ? const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)
        : null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(CurrencyFormatter.formatIdr(amount), style: style),
      ],
    );
  }
}

class _MobileBottomSwitcher extends StatelessWidget {
  const _MobileBottomSwitcher({
    required this.tabIndex,
    required this.cartQty,
    required this.grandTotal,
    required this.onSwitch,
  });

  final int tabIndex;
  final double cartQty;
  final int grandTotal;
  final ValueChanged<int> onSwitch;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<int>(
              segments: [
                const ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.grid_view),
                  label: Text('Produk'),
                ),
                ButtonSegment(
                  value: 1,
                  icon: const Icon(Icons.shopping_cart),
                  label: Text(
                    'Keranjang (${cartQty.toInt()} • ${CurrencyFormatter.formatIdr(grandTotal)})',
                  ),
                ),
              ],
              selected: {tabIndex},
              onSelectionChanged: (set) => onSwitch(set.first),
            ),
          ),
        ],
      ),
    );
  }
}
