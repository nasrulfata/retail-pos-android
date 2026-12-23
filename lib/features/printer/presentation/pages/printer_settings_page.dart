import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/printer/domain/entities/printer_entities.dart';
import 'package:retail_pos/features/printer/presentation/providers/printer_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class PrinterSettingsPage extends ConsumerStatefulWidget {
  const PrinterSettingsPage({super.key});

  @override
  ConsumerState<PrinterSettingsPage> createState() =>
      _PrinterSettingsPageState();
}

class _PrinterSettingsPageState extends ConsumerState<PrinterSettingsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actor = ref.watch(authProvider).currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Printer Thermal ESC/POS'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Daftar Printer'),
            Tab(text: 'Antrean Cetak'),
          ],
        ),
      ),
      floatingActionButton: actor == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showAddPrinterDialog(context, actor),
              icon: const Icon(Icons.add),
              label: const Text('Tambah Printer'),
            ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _PrintersTab(
            actor: actor,
            onTestPrint: _runTestPrint,
            onPreview: _showTestPreview,
          ),
          _PrintJobsTab(
            onRetry: (job) async {
              final res =
                  await ref.read(printServiceProvider).retryPrintJob(job);
              ref.invalidate(printJobsListProvider);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      res.success
                          ? 'Cetak ulang berhasil.'
                          : 'Gagal: ${res.errorMessage}',
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _runTestPrint(PrinterDeviceEntity printer) async {
    final res = await ref.read(printServiceProvider).testPrint(printer);
    ref.invalidate(printJobsListProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.success
              ? 'Test print berhasil dikirim ke ${printer.name}.'
              : 'Test print gagal: ${res.errorMessage}',
        ),
      ),
    );
  }

  Future<void> _showTestPreview(PrinterDeviceEntity printer) async {
    final store =
        await ref.read(printerRepositoryProvider).getStoreReceiptInfo();
    final output = ref.read(escPosGeneratorProvider).buildTestReceipt(
          store: store,
          printerName: printer.name,
          paperWidth: printer.paperWidth,
          autoCut: printer.autoCut,
        );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Preview Struk (${printer.paperWidth}mm)'),
        content: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(12),
            color: Colors.grey.shade100,
            child: Text(
              output.previewText,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: Colors.black87,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddPrinterDialog(
    BuildContext context,
    UserEntity actor,
  ) async {
    var type = PrinterConnectionType.bluetooth;
    final nameCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final portCtrl = TextEditingController(text: '9100');
    var paperWidth = 58;
    var isDefault = true;
    var autoCut = true;
    List<DiscoveredPrinterDevice> discovered = [];
    String? scanError;
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Tambah Printer Thermal'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<PrinterConnectionType>(
                      initialValue: type,
                      decoration:
                          const InputDecoration(labelText: 'Tipe Koneksi'),
                      items: PrinterConnectionType.values
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text(t.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() {
                            type = v;
                            discovered = [];
                            scanError = null;
                          });
                        }
                      },
                    ),
                    if (type != PrinterConnectionType.lan) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.search),
                        label: Text(
                          type == PrinterConnectionType.bluetooth
                              ? 'Scan Bluetooth Terhubung'
                              : 'Deteksi Printer USB',
                        ),
                        onPressed: () async {
                          try {
                            final bridge =
                                ref.read(androidPrinterBridgeProvider);
                            final list = type == PrinterConnectionType.bluetooth
                                ? await bridge.getPairedBluetoothDevices()
                                : await bridge.listUsbPrinters();
                            setState(() {
                              discovered = list;
                              scanError = list.isEmpty
                                  ? 'Tidak ada perangkat ditemukan.'
                                  : null;
                            });
                          } on AppFailure catch (e) {
                            setState(() => scanError = e.message);
                          }
                        },
                      ),
                      if (scanError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            scanError!,
                            style: TextStyle(
                              color: Theme.of(ctx).colorScheme.error,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ...discovered.map(
                        (d) => ListTile(
                          dense: true,
                          title: Text(d.name),
                          subtitle: Text(d.address),
                          onTap: () {
                            nameCtrl.text = d.name;
                            addressCtrl.text = d.address;
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: nameCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Nama Printer'),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Wajib diisi'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: addressCtrl,
                      decoration: InputDecoration(
                        labelText: type == PrinterConnectionType.lan
                            ? 'IP Address (misal: 192.168.1.100)'
                            : 'Alamat MAC / USB Device Name',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Wajib diisi'
                          : null,
                    ),
                    if (type == PrinterConnectionType.lan) ...[
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: portCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(labelText: 'Port'),
                      ),
                    ],
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      initialValue: paperWidth,
                      decoration:
                          const InputDecoration(labelText: 'Ukuran Kertas'),
                      items: const [
                        DropdownMenuItem(value: 58, child: Text('58 mm')),
                        DropdownMenuItem(value: 80, child: Text('80 mm')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => paperWidth = v);
                      },
                    ),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Potong Kertas Otomatis (Auto Cut)'),
                      value: autoCut,
                      onChanged: (v) => setState(() => autoCut = v),
                    ),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Jadikan Printer Default'),
                      value: isDefault,
                      onChanged: (v) => setState(() => isDefault = v),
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
                try {
                  await ref.read(printerRepositoryProvider).savePrinter(
                        actor: actor,
                        name: nameCtrl.text,
                        connectionType: type,
                        address: addressCtrl.text,
                        port: int.tryParse(portCtrl.text) ?? 9100,
                        paperWidth: paperWidth,
                        isDefault: isDefault,
                        autoCut: autoCut,
                      );
                  ref.invalidate(printersListProvider);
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
      ),
    );
  }
}

class _PrintersTab extends ConsumerWidget {
  const _PrintersTab({
    required this.actor,
    required this.onTestPrint,
    required this.onPreview,
  });

  final UserEntity? actor;
  final ValueChanged<PrinterDeviceEntity> onTestPrint;
  final ValueChanged<PrinterDeviceEntity> onPreview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final printersAsync = ref.watch(printersListProvider);
    return printersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorStateView(message: err.toString()),
      data: (printers) {
        if (printers.isEmpty) {
          return const EmptyStateView(
            icon: Icons.print_outlined,
            title: 'Belum ada printer terdaftar',
            subtitle:
                'Tambahkan printer Bluetooth, USB OTG, atau LAN untuk mencetak struk.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: printers.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, idx) {
            final p = printers[idx];
            return Card(
              child: ListTile(
                leading: Icon(
                  switch (p.connectionType) {
                    PrinterConnectionType.bluetooth => Icons.bluetooth,
                    PrinterConnectionType.usb => Icons.usb,
                    PrinterConnectionType.lan => Icons.lan,
                  },
                ),
                title: Row(
                  children: [
                    Expanded(child: Text(p.name)),
                    if (p.isDefault)
                      const Chip(label: Text('Default')),
                  ],
                ),
                subtitle: Text(
                  '${p.connectionType.label} • ${p.address}'
                  '${p.connectionType == PrinterConnectionType.lan ? ':${p.port}' : ''} • ${p.paperWidth}mm',
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (val) async {
                    switch (val) {
                      case 'test':
                        onTestPrint(p);
                      case 'preview':
                        onPreview(p);
                      case 'default':
                        if (actor != null) {
                          await ref
                              .read(printerRepositoryProvider)
                              .setDefaultPrinter(actor: actor!, printerId: p.id);
                          ref.invalidate(printersListProvider);
                        }
                      case 'delete':
                        if (actor != null) {
                          await ref
                              .read(printerRepositoryProvider)
                              .deletePrinter(actor: actor!, printerId: p.id);
                          ref.invalidate(printersListProvider);
                        }
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'test',
                      child: Text('Test Print'),
                    ),
                    const PopupMenuItem(
                      value: 'preview',
                      child: Text('Print Preview'),
                    ),
                    if (!p.isDefault)
                      const PopupMenuItem(
                        value: 'default',
                        child: Text('Jadikan Default'),
                      ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Hapus'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _PrintJobsTab extends ConsumerWidget {
  const _PrintJobsTab({required this.onRetry});

  final ValueChanged<PrintJobEntity> onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsAsync = ref.watch(printJobsListProvider);
    return jobsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorStateView(message: err.toString()),
      data: (jobs) {
        if (jobs.isEmpty) {
          return const EmptyStateView(
            icon: Icons.receipt_outlined,
            title: 'Belum ada riwayat cetak',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: jobs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, idx) {
            final job = jobs[idx];
            final isFailed = job.status == 'failed';
            return Card(
              child: ListTile(
                leading: Icon(
                  isFailed
                      ? Icons.error_outline
                      : (job.status == 'success'
                          ? Icons.check_circle_outline
                          : Icons.hourglass_top),
                  color: isFailed
                      ? Theme.of(context).colorScheme.error
                      : (job.status == 'success' ? Colors.green : null),
                ),
                title: Text(
                  '${job.referenceType.toUpperCase()} • ${job.status.toUpperCase()}',
                ),
                subtitle: Text(
                  '${DateTimeHelper.formatDateTime(job.createdAt)}'
                  '${job.errorMessage != null ? '\n${job.errorMessage}' : ''}',
                ),
                trailing: isFailed
                    ? TextButton(
                        onPressed: () => onRetry(job),
                        child: const Text('Retry'),
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}
