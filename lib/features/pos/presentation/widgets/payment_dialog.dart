import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/settings/domain/entities/payment_settings_entities.dart';
import 'package:retail_pos/features/settings/presentation/providers/payment_settings_provider.dart';

class PaymentDialog extends ConsumerStatefulWidget {
  const PaymentDialog({
    super.key,
    required this.grandTotal,
  });

  final int grandTotal;

  @override
  ConsumerState<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends ConsumerState<PaymentDialog> {
  final List<_PaymentDraft> _entries = [];
  PaymentMethod _selectedMethod = PaymentMethod.cash;
  late final TextEditingController _amountCtrl;
  final TextEditingController _refCtrl = TextEditingController();
  bool _isSplitMode = false;
  String? _selectedBankId;
  String? _selectedQrisId;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(text: '${widget.grandTotal}');
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  int get _singleAmount => int.tryParse(_amountCtrl.text) ?? 0;

  int get _splitPaidTotal =>
      _entries.fold<int>(0, (sum, e) => sum + e.amount);

  int get _effectivePaid => _isSplitMode ? _splitPaidTotal : _singleAmount;

  int get _change => _effectivePaid > widget.grandTotal
      ? _effectivePaid - widget.grandTotal
      : 0;

  int get _remaining => widget.grandTotal > _effectivePaid
      ? widget.grandTotal - _effectivePaid
      : 0;

  void _addSplitEntry() {
    final amount = int.tryParse(_amountCtrl.text) ?? 0;
    if (amount <= 0) return;
    setState(() {
      _entries.add(
        _PaymentDraft(
          method: _selectedMethod,
          amount: amount,
          referenceNo: _refCtrl.text.trim(),
          bankAccountId:
              _selectedMethod == PaymentMethod.transfer ? _selectedBankId : null,
          qrisConfigId:
              _selectedMethod == PaymentMethod.qris ? _selectedQrisId : null,
        ),
      );
      _refCtrl.clear();
      final nextRemaining = widget.grandTotal - _splitPaidTotal;
      _amountCtrl.text = nextRemaining > 0 ? '$nextRemaining' : '0';
    });
  }

  void _confirm() {
    if (_effectivePaid < widget.grandTotal) return;
    if (_isSplitMode) {
      Navigator.of(context).pop(
        _entries
            .map(
              (e) => PaymentEntry(
                method: e.method,
                amount: e.amount,
                referenceNo: e.referenceNo,
                bankAccountId: e.bankAccountId,
                qrisConfigId: e.qrisConfigId,
              ),
            )
            .toList(),
      );
    } else {
      Navigator.of(context).pop([
        PaymentEntry(
          method: _selectedMethod,
          amount: _singleAmount,
          referenceNo: _refCtrl.text.trim(),
          bankAccountId:
              _selectedMethod == PaymentMethod.transfer ? _selectedBankId : null,
          qrisConfigId:
              _selectedMethod == PaymentMethod.qris ? _selectedQrisId : null,
        ),
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canPay = _effectivePaid >= widget.grandTotal &&
        (!_isSplitMode || _entries.isNotEmpty);

    final methodsAsync = ref.watch(activePaymentMethodsProvider);
    final banksAsync = ref.watch(activeBankAccountsProvider);
    final qrisAsync = ref.watch(activeQrisConfigsProvider);

    final availableMethods = methodsAsync.maybeWhen(
      data: (list) {
        final active = list
            .map((m) => PaymentMethod.values.where((e) => e.code == m.code))
            .expand((e) => e)
            .toList();
        return active.isNotEmpty ? active : PaymentMethod.values;
      },
      orElse: () => PaymentMethod.values,
    );

    if (!availableMethods.contains(_selectedMethod)) {
      _selectedMethod = availableMethods.first;
    }

    final banks = banksAsync.valueOrNull ?? const <BankAccountEntity>[];
    if (_selectedBankId == null && banks.isNotEmpty) {
      final def = banks.where((b) => b.isDefault).firstOrNull ?? banks.first;
      _selectedBankId = def.id;
    }
    final activeBank = banks.where((b) => b.id == _selectedBankId).firstOrNull;

    final qrisList = qrisAsync.valueOrNull ?? const <QrisConfigEntity>[];
    if (_selectedQrisId == null && qrisList.isNotEmpty) {
      final def =
          qrisList.where((q) => q.isDefault).firstOrNull ?? qrisList.first;
      _selectedQrisId = def.id;
    }
    final activeQris =
        qrisList.where((q) => q.id == _selectedQrisId).firstOrNull;

    return AlertDialog(
      title: const Text('Pembayaran'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total Tagihan'),
                        Text(
                          CurrencyFormatter.formatIdr(widget.grandTotal),
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_remaining > 0 ? 'Kurang' : 'Kembalian'),
                        Text(
                          CurrencyFormatter.formatIdr(
                            _remaining > 0 ? _remaining : _change,
                          ),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: _remaining > 0
                                ? theme.colorScheme.error
                                : Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Split Payment (Multi Metode)'),
                value: _isSplitMode,
                onChanged: (v) {
                  setState(() {
                    _isSplitMode = v;
                    _entries.clear();
                    _amountCtrl.text = '${widget.grandTotal}';
                  });
                },
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: availableMethods.map((m) {
                  return ChoiceChip(
                    label: Text(m.label),
                    selected: _selectedMethod == m,
                    onSelected: (_) => setState(() => _selectedMethod = m),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              if (_selectedMethod == PaymentMethod.transfer &&
                  banks.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: _selectedBankId,
                  decoration: const InputDecoration(
                    labelText: 'Pilih Rekening Bank',
                    isDense: true,
                  ),
                  items: banks
                      .map(
                        (b) => DropdownMenuItem(
                          value: b.id,
                          child: Text(
                            '${b.bankName} - ${b.accountNumber}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _selectedBankId = v),
                ),
                if (activeBank != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                activeBank.bankName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text('No. Rek: ${activeBank.accountNumber}'),
                              Text('a.n. ${activeBank.accountHolder}'),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Salin No. Rekening',
                          icon: const Icon(Icons.copy, size: 18),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: activeBank.accountNumber),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Nomor rekening disalin'),
                                duration: Duration(seconds: 1),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
              ],
              if (_selectedMethod == PaymentMethod.qris &&
                  qrisList.isNotEmpty) ...[
                if (qrisList.length > 1)
                  DropdownButtonFormField<String>(
                    initialValue: _selectedQrisId,
                    decoration: const InputDecoration(
                      labelText: 'Pilih QRIS Toko',
                      isDense: true,
                    ),
                    items: qrisList
                        .map(
                          (q) => DropdownMenuItem(
                            value: q.id,
                            child: Text(q.merchantName),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _selectedQrisId = v),
                  ),
                if (activeQris != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        Text(
                          activeQris.merchantName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        if (activeQris.description.isNotEmpty)
                          Text(
                            activeQris.description,
                            style: theme.textTheme.bodySmall,
                          ),
                        if ((activeQris.imagePath ?? '').isNotEmpty &&
                            File(activeQris.imagePath!).existsSync()) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(activeQris.imagePath!),
                              height: 150,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration:
                    const InputDecoration(labelText: 'Nominal Bayar (Rp)'),
                onChanged: (_) => setState(() {}),
              ),
              if (!_isSplitMode && _selectedMethod == PaymentMethod.cash) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    ActionChip(
                      label: const Text('Uang Pas'),
                      onPressed: () => setState(
                        () => _amountCtrl.text = '${widget.grandTotal}',
                      ),
                    ),
                    for (final preset in [20000, 50000, 100000])
                      ActionChip(
                        label: Text(CurrencyFormatter.formatIdr(preset)),
                        onPressed: () =>
                            setState(() => _amountCtrl.text = '$preset'),
                      ),
                  ],
                ),
              ],
              if (_selectedMethod != PaymentMethod.cash) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _refCtrl,
                  decoration: const InputDecoration(
                    labelText: 'No. Referensi (Opsional)',
                  ),
                ),
              ],
              if (_isSplitMode) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _addSplitEntry,
                  icon: const Icon(Icons.add),
                  label: const Text('Tambah ke Daftar Pembayaran'),
                ),
                const SizedBox(height: 8),
                ..._entries.asMap().entries.map((entry) {
                  final i = entry.key;
                  final e = entry.value;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.method.label),
                    subtitle: e.referenceNo.isEmpty ? null : Text(e.referenceNo),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          CurrencyFormatter.formatIdr(e.amount),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() => _entries.removeAt(i)),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: canPay ? _confirm : null,
          child: const Text('Selesaikan Pembayaran'),
        ),
      ],
    );
  }
}

class _PaymentDraft {
  _PaymentDraft({
    required this.method,
    required this.amount,
    required this.referenceNo,
    this.bankAccountId,
    this.qrisConfigId,
  });

  final PaymentMethod method;
  final int amount;
  final String referenceNo;
  final String? bankAccountId;
  final String? qrisConfigId;
}
