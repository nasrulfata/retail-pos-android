import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/cash_shift/domain/entities/cash_shift_entity.dart';
import 'package:retail_pos/features/cash_shift/presentation/providers/cash_shift_provider.dart';
import 'package:retail_pos/features/printer/presentation/providers/printer_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class ShiftPage extends ConsumerWidget {
  const ShiftPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).currentUser;
    final activeSummaryAsync = ref.watch(activeShiftSummaryProvider);
    final historyAsync = ref.watch(shiftHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shift Kasir'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(activeShiftProvider);
              ref.invalidate(activeShiftSummaryProvider);
              ref.invalidate(shiftHistoryProvider);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          activeSummaryAsync.when(
            loading: () => const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (err, _) => ErrorStateView(message: err.toString()),
            data: (summary) {
              if (summary == null) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        const Icon(Icons.lock_clock_outlined, size: 44),
                        const SizedBox(height: 8),
                        Text(
                          'Belum Ada Shift Aktif',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Buka shift terlebih dahulu sebelum melakukan transaksi kasir.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        if (user != null)
                          FilledButton.icon(
                            onPressed: () =>
                                _showOpenShiftDialog(context, ref, user),
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Buka Shift Sekarang'),
                          ),
                      ],
                    ),
                  ),
                );
              }
              return _ActiveShiftCard(
                summary: summary,
                onCashIn: user == null
                    ? null
                    : () => _showCashTxDialog(
                          context,
                          ref,
                          user,
                          summary.shift.id,
                          'cash_in',
                        ),
                onCashOut: user == null
                    ? null
                    : () => _showCashTxDialog(
                          context,
                          ref,
                          user,
                          summary.shift.id,
                          'cash_out',
                        ),
                onCloseShift: user == null
                    ? null
                    : () => _showCloseShiftDialog(
                          context,
                          ref,
                          user,
                          summary,
                        ),
                onPrintShift: () async {
                  final res = await ref
                      .read(printServiceProvider)
                      .printShiftReceipt(summary: summary);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          res.success
                              ? 'Laporan shift dikirim ke printer.'
                              : 'Gagal cetak: ${res.errorMessage}',
                        ),
                      ),
                    );
                  }
                },
              );
            },
          ),
          const SizedBox(height: 16),
          Text(
            'Riwayat Shift',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          historyAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => ErrorStateView(message: err.toString()),
            data: (shifts) {
              if (shifts.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.history,
                  title: 'Belum ada riwayat shift',
                );
              }
              return Column(
                children: shifts.map((s) {
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        s.isOpen ? Icons.timelapse : Icons.check_circle_outline,
                        color: s.isOpen ? Colors.green : null,
                      ),
                      title: Text('${s.cashierName} • ${s.status.toUpperCase()}'),
                      subtitle: Text(
                        'Buka: ${DateTimeHelper.formatDateTime(s.openedAt)}\n'
                        'Modal: ${CurrencyFormatter.formatIdr(s.openingCash)}'
                        '${s.actualCash != null ? ' • Aktual: ${CurrencyFormatter.formatIdr(s.actualCash!)}' : ''}',
                      ),
                      isThreeLine: true,
                      trailing: s.differenceCash != null
                          ? Text(
                              'Selisih\n${CurrencyFormatter.formatIdr(s.differenceCash!)}',
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: s.differenceCash == 0
                                    ? Colors.green
                                    : Colors.orange,
                              ),
                            )
                          : null,
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showOpenShiftDialog(
    BuildContext context,
    WidgetRef ref,
    UserEntity user,
  ) async {
    final cashCtrl = TextEditingController(text: '0');
    final notesCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buka Shift Kasir'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: cashCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Modal Awal Laci (Rp)',
                ),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Catatan (Opsional)',
                ),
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
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(cashShiftRepositoryProvider).openShift(
                      actor: user,
                      openingCash: int.parse(cashCtrl.text),
                      notes: notesCtrl.text,
                    );
                ref.invalidate(activeShiftProvider);
                ref.invalidate(activeShiftSummaryProvider);
                ref.invalidate(shiftHistoryProvider);
                if (ctx.mounted) Navigator.of(ctx).pop();
              } on AppFailure catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.message)),
                  );
                }
              }
            },
            child: const Text('Buka Shift'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCashTxDialog(
    BuildContext context,
    WidgetRef ref,
    UserEntity user,
    String shiftId,
    String type,
  ) async {
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(type == 'cash_in' ? 'Kas Masuk' : 'Kas Keluar'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Nominal (Rp)'),
                validator: (v) =>
                    (v == null || (int.tryParse(v) ?? 0) <= 0)
                        ? 'Harus > 0'
                        : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Keterangan'),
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
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(cashShiftRepositoryProvider).addCashTransaction(
                      actor: user,
                      shiftId: shiftId,
                      type: type,
                      amount: int.parse(amountCtrl.text),
                      description: descCtrl.text,
                    );
                ref.invalidate(activeShiftSummaryProvider);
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
    );
  }

  Future<void> _showCloseShiftDialog(
    BuildContext context,
    WidgetRef ref,
    UserEntity user,
    ShiftSummaryEntity summary,
  ) async {
    final actualCtrl =
        TextEditingController(text: '${summary.expectedCash}');
    final notesCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tutup Shift Kasir'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Saldo Diharapkan: ${CurrencyFormatter.formatIdr(summary.expectedCash)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: actualCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Uang Tunai Aktual (Rp)',
                ),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Catatan Penutupan',
                ),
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
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(cashShiftRepositoryProvider).closeShift(
                      actor: user,
                      shiftId: summary.shift.id,
                      actualCash: int.parse(actualCtrl.text),
                      notes: notesCtrl.text,
                    );
                ref.invalidate(activeShiftProvider);
                ref.invalidate(activeShiftSummaryProvider);
                ref.invalidate(shiftHistoryProvider);
                if (ctx.mounted) Navigator.of(ctx).pop();
              } on AppFailure catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(e.message)),
                  );
                }
              }
            },
            child: const Text('Tutup Shift'),
          ),
        ],
      ),
    );
  }
}

class _ActiveShiftCard extends StatelessWidget {
  const _ActiveShiftCard({
    required this.summary,
    this.onCashIn,
    this.onCashOut,
    this.onCloseShift,
    this.onPrintShift,
  });

  final ShiftSummaryEntity summary;
  final VoidCallback? onCashIn;
  final VoidCallback? onCashOut;
  final VoidCallback? onCloseShift;
  final VoidCallback? onPrintShift;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Shift Aktif: ${summary.shift.cashierName}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Chip(
                  label: const Text('OPEN'),
                  backgroundColor: Colors.green.withValues(alpha: 0.15),
                ),
              ],
            ),
            Text(
              'Dibuka: ${DateTimeHelper.formatDateTime(summary.shift.openedAt)}',
              style: theme.textTheme.bodySmall,
            ),
            const Divider(height: 20),
            _RowStat('Modal Awal', summary.shift.openingCash),
            _RowStat('Penerimaan Tunai', summary.cashSalesTotal),
            _RowStat('Penerimaan Non-Tunai', summary.nonCashSalesTotal),
            _RowStat('Kas Masuk', summary.cashInTotal),
            _RowStat('Kas Keluar', -summary.cashOutTotal),
            _RowStat('Pengembalian Tunai', -summary.cashRefundTotal),
            const Divider(height: 20),
            _RowStat(
              'Saldo Diharapkan',
              summary.expectedCash,
              isBold: true,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onCashIn,
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Kas Masuk'),
                ),
                OutlinedButton.icon(
                  onPressed: onCashOut,
                  icon: const Icon(Icons.remove_circle_outline),
                  label: const Text('Kas Keluar'),
                ),
                FilledButton.icon(
                  onPressed: onCloseShift,
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('Tutup Shift'),
                ),
                OutlinedButton.icon(
                  onPressed: onPrintShift,
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Cetak'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RowStat extends StatelessWidget {
  const _RowStat(this.label, this.amount, {this.isBold = false});

  final String label;
  final int amount;
  final bool isBold;

  @override
  Widget build(BuildContext context) {
    final style = isBold
        ? const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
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
