import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/invoices/domain/entities/invoice_entities.dart';
import 'package:retail_pos/features/invoices/presentation/providers/invoice_provider.dart';
import 'package:retail_pos/features/printer/presentation/providers/printer_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class InvoicePreviewPage extends ConsumerWidget {
  const InvoicePreviewPage({
    super.key,
    required this.saleId,
    this.initialInvoice,
  });

  final String saleId;
  final InvoiceEntity? initialInvoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoiceAsync = ref.watch(invoiceDetailProvider(saleId));
    final invoice = invoiceAsync.valueOrNull ?? initialInvoice;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Preview Invoice'),
        actions: invoice == null
            ? null
            : [
                IconButton(
                  tooltip: 'Bagikan PDF',
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () => _sharePdf(context, ref, invoice),
                ),
                IconButton(
                  tooltip: 'Cetak Ulang Struk Thermal',
                  icon: const Icon(Icons.print_outlined),
                  onPressed: () => _reprintThermal(context, ref, invoice),
                ),
              ],
      ),
      body: invoice != null
          ? _InvoiceBody(
              invoice: invoice,
              onDownloadPdf: ({required bool pickFolder}) =>
                  _downloadPdf(context, ref, invoice, pickFolder: pickFolder),
              onSharePdf: () => _sharePdf(context, ref, invoice),
              onReprintThermal: () => _reprintThermal(context, ref, invoice),
            )
          : invoiceAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ErrorStateView(message: err.toString()),
              data: (_) => const EmptyStateView(
                icon: Icons.receipt_long_outlined,
                title: 'Invoice tidak ditemukan',
              ),
            ),
    );
  }

  Future<void> _downloadPdf(
    BuildContext context,
    WidgetRef ref,
    InvoiceEntity invoice, {
    required bool pickFolder,
  }) async {
    try {
      final saved = await ref
          .read(invoicePdfServiceProvider)
          .savePdf(invoice: invoice, pickDirectory: pickFolder);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('PDF Invoice Tersimpan'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Nama File: ${saved.fileName}'),
              const SizedBox(height: 6),
              Text(
                'Lokasi: ${saved.filePath}',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _sharePdf(context, ref, invoice);
              },
              child: const Text('Bagikan'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
    } on AppFailure catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan PDF: $e')),
        );
      }
    }
  }

  Future<void> _sharePdf(
    BuildContext context,
    WidgetRef ref,
    InvoiceEntity invoice,
  ) async {
    try {
      await ref.read(invoicePdfServiceProvider).sharePdf(invoice);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membagikan invoice: $e')),
        );
      }
    }
  }

  Future<void> _reprintThermal(
    BuildContext context,
    WidgetRef ref,
    InvoiceEntity invoice,
  ) async {
    final res = await ref.read(printServiceProvider).printSaleReceipt(
          sale: invoice.toSaleEntity(),
          cashierName: invoice.cashierName,
        );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.success
                ? 'Struk ${invoice.invoiceNumber} dikirim ke printer thermal.'
                : 'Gagal cetak: ${res.errorMessage}',
          ),
        ),
      );
    }
  }
}

class _InvoiceBody extends StatelessWidget {
  const _InvoiceBody({
    required this.invoice,
    required this.onDownloadPdf,
    required this.onSharePdf,
    required this.onReprintThermal,
  });

  final InvoiceEntity invoice;
  final Future<void> Function({required bool pickFolder}) onDownloadPdf;
  final VoidCallback onSharePdf;
  final VoidCallback onReprintThermal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateStr = DateFormat('dd MMM yyyy').format(invoice.issuedAt);
    final timeStr = DateFormat('HH:mm').format(invoice.issuedAt);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Header Toko & Judul INVOICE
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (invoice.store.logoPath != null &&
                        invoice.store.logoPath!.isNotEmpty &&
                        File(invoice.store.logoPath!).existsSync()) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(invoice.store.logoPath!),
                          width: 52,
                          height: 52,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            invoice.store.storeName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (invoice.store.address.isNotEmpty)
                            Text(
                              invoice.store.address,
                              style: theme.textTheme.bodySmall,
                            ),
                          if (invoice.store.phone.isNotEmpty)
                            Text(
                              'Telp: ${invoice.store.phone}',
                              style: theme.textTheme.bodySmall,
                            ),
                          if (invoice.store.email.isNotEmpty)
                            Text(
                              invoice.store.email,
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'INVOICE',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _StatusBadge(status: invoice.status),
                      ],
                    ),
                  ],
                ),
                const Divider(height: 24),

                // 2. Nomor Invoice, Tanggal & Pelanggan
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kepada:',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            invoice.customer.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if (invoice.customer.phone.isNotEmpty)
                            Text(
                              invoice.customer.phone,
                              style: theme.textTheme.bodySmall,
                            ),
                          if (invoice.customer.address.isNotEmpty)
                            Text(
                              invoice.customer.address,
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          invoice.invoiceNumber,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '$dateStr • $timeStr WIB',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          'Kasir: ${invoice.cashierName}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 3. Tabel Item Penjualan
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowHeight: 36,
                    dataRowMinHeight: 36,
                    dataRowMaxHeight: 52,
                    columnSpacing: 14,
                    columns: const [
                      DataColumn(label: Text('No')),
                      DataColumn(label: Text('Produk')),
                      DataColumn(label: Text('SKU')),
                      DataColumn(label: Text('Qty'), numeric: true),
                      DataColumn(label: Text('Harga'), numeric: true),
                      DataColumn(label: Text('Diskon'), numeric: true),
                      DataColumn(label: Text('Subtotal'), numeric: true),
                    ],
                    rows: invoice.items.asMap().entries.map((entry) {
                      final idx = entry.key + 1;
                      final item = entry.value;
                      return DataRow(
                        cells: [
                          DataCell(Text('$idx')),
                          DataCell(Text(item.productName)),
                          DataCell(Text(item.sku)),
                          DataCell(
                            Text(CurrencyFormatter.formatNumber(item.qty)),
                          ),
                          DataCell(
                            Text(CurrencyFormatter.formatIdr(item.sellPrice)),
                          ),
                          DataCell(
                            Text(
                              CurrencyFormatter.formatIdr(item.discountAmount),
                            ),
                          ),
                          DataCell(
                            Text(
                              CurrencyFormatter.formatIdr(item.lineTotal),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
                const Divider(height: 24),

                // 4. Ringkasan Pembayaran
                _SummaryLine('Subtotal', invoice.subtotal),
                _SummaryLine('Diskon', -invoice.discountAmount),
                if (invoice.taxAmount > 0)
                  _SummaryLine('Pajak', invoice.taxAmount),
                if (invoice.extraFee > 0)
                  _SummaryLine('Biaya Tambahan', invoice.extraFee),
                const Divider(),
                _SummaryLine('Total Tagihan', invoice.totalAmount, isBold: true),
                _SummaryLine('Jumlah Dibayar', invoice.paidAmount),
                _SummaryLine('Kembalian', invoice.changeAmount),
                if (invoice.balanceDue > 0)
                  _SummaryLine(
                    'Sisa Tagihan',
                    invoice.balanceDue,
                    isBold: true,
                  ),
                const SizedBox(height: 12),

                // 5. Rincian Metode Pembayaran & Snapshot Rekening/QRIS
                Text(
                  'Metode Pembayaran:',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                ...invoice.payments.map(
                  (p) => Text(
                    '• ${p.method.label}: ${CurrencyFormatter.formatIdr(p.amount)}'
                    '${p.referenceNo.isNotEmpty ? ' (Ref: ${p.referenceNo})' : ''}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (invoice.usedTransfer && invoice.paymentInfo.hasBankInfo) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Info Rekening Transfer',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        if (invoice.paymentInfo.bankName.isNotEmpty)
                          Text('Bank: ${invoice.paymentInfo.bankName}'),
                        if (invoice.paymentInfo.bankHolder.isNotEmpty)
                          Text('Pemilik: ${invoice.paymentInfo.bankHolder}'),
                        if (invoice.paymentInfo.bankNumber.isNotEmpty)
                          Text('No. Rek: ${invoice.paymentInfo.bankNumber}'),
                      ],
                    ),
                  ),
                ],
                if (invoice.usedQris && invoice.paymentInfo.hasQrisInfo) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        if (invoice.paymentInfo.qrisImagePath.isNotEmpty &&
                            File(invoice.paymentInfo.qrisImagePath)
                                .existsSync()) ...[
                          Image.file(
                            File(invoice.paymentInfo.qrisImagePath),
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Info Pembayaran QRIS',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              if (invoice.paymentInfo.qrisLabel.isNotEmpty)
                                Text(
                                  'Merchant: ${invoice.paymentInfo.qrisLabel}',
                                ),
                              if (invoice.paymentInfo.qrisNote.isNotEmpty)
                                Text(invoice.paymentInfo.qrisNote),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (invoice.notes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Catatan: ${invoice.notes}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const Divider(height: 24),
                Text(
                  invoice.store.receiptFooter.replaceAll('\n', ' • '),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => onDownloadPdf(pickFolder: false),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Download PDF'),
            ),
            OutlinedButton.icon(
              onPressed: () => onDownloadPdf(pickFolder: true),
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('Simpan ke Folder'),
            ),
            OutlinedButton.icon(
              onPressed: onSharePdf,
              icon: const Icon(Icons.share_outlined),
              label: const Text('Bagikan Invoice'),
            ),
            OutlinedButton.icon(
              onPressed: onReprintThermal,
              icon: const Icon(Icons.print_outlined),
              label: const Text('Cetak Ulang Struk'),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final InvoiceStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      InvoiceStatus.paid => Colors.green,
      InvoiceStatus.partial => Colors.orange,
      InvoiceStatus.unpaid => Colors.red,
      InvoiceStatus.voided => Colors.red.shade900,
      InvoiceStatus.returnedPartial => Colors.deepOrange,
      InvoiceStatus.returnedFull => Colors.purple,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color),
      ),
      child: Text(
        status.label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine(this.label, this.amount, {this.isBold = false});

  final String label;
  final int amount;
  final bool isBold;

  @override
  Widget build(BuildContext context) {
    final style = isBold ? const TextStyle(fontWeight: FontWeight.bold) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(CurrencyFormatter.formatIdr(amount), style: style),
        ],
      ),
    );
  }
}
