import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/invoices/domain/entities/invoice_entities.dart';
import 'package:retail_pos/features/invoices/presentation/pages/invoice_preview_page.dart';
import 'package:retail_pos/features/invoices/presentation/providers/invoice_provider.dart';
import 'package:retail_pos/shared/models/date_filter.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class InvoiceHistoryPage extends ConsumerStatefulWidget {
  const InvoiceHistoryPage({super.key});

  @override
  ConsumerState<InvoiceHistoryPage> createState() => _InvoiceHistoryPageState();
}

class _InvoiceHistoryPageState extends ConsumerState<InvoiceHistoryPage> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(invoiceFilterProvider);
    final invoicesAsync = ref.watch(invoiceHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Invoice'),
        actions: [
          IconButton(
            tooltip: 'Filter Tanggal',
            icon: const Icon(Icons.date_range_outlined),
            onPressed: () async {
              final picked = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 1)),
              );
              if (picked != null) {
                ref.read(invoiceFilterProvider.notifier).state = filter.copyWith(
                  dateRange: DateRangeFilter.fromPreset(
                    DateFilterPreset.custom,
                    customStart: picked.start,
                    customEnd: picked.end,
                  ),
                );
              }
            },
          ),
          if (filter.dateRange != null || filter.status != null)
            IconButton(
              tooltip: 'Reset Filter',
              icon: const Icon(Icons.filter_alt_off_outlined),
              onPressed: () {
                _searchCtrl.clear();
                ref.read(invoiceFilterProvider.notifier).state =
                    const InvoiceFilter();
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Cari nomor invoice, pelanggan, atau kasir...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          ref.read(invoiceFilterProvider.notifier).state =
                              filter.copyWith(query: '');
                        },
                      )
                    : null,
              ),
              onChanged: (v) => ref.read(invoiceFilterProvider.notifier).state =
                  filter.copyWith(query: v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('Semua'),
                    selected: filter.status == null,
                    onSelected: (_) => ref
                        .read(invoiceFilterProvider.notifier)
                        .state = filter.copyWith(clearStatus: true),
                  ),
                ),
                ...InvoiceStatus.values.map(
                  (st) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(st.label),
                      selected: filter.status == st,
                      onSelected: (_) => ref
                          .read(invoiceFilterProvider.notifier)
                          .state = filter.copyWith(status: st),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: invoicesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ErrorStateView(
                message: err.toString(),
                onRetry: () => ref.invalidate(invoiceHistoryProvider),
              ),
              data: (invoices) {
                if (invoices.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.receipt_long_outlined,
                    title: 'Belum ada riwayat invoice',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: invoices.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final inv = invoices[idx];
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.description_outlined),
                        ),
                        title: Text(inv.invoiceNumber),
                        subtitle: Text(
                          '${inv.customer.name} • Kasir: ${inv.cashierName}\n'
                          '${DateTimeHelper.formatDateTime(inv.issuedAt)}',
                        ),
                        isThreeLine: true,
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              CurrencyFormatter.formatIdr(inv.totalAmount),
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              inv.status.label,
                              style: TextStyle(
                                fontSize: 11,
                                color: inv.status == InvoiceStatus.paid
                                    ? Colors.green
                                    : Colors.orange,
                              ),
                            ),
                          ],
                        ),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => InvoicePreviewPage(
                                saleId: inv.saleId,
                                initialInvoice: inv,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
