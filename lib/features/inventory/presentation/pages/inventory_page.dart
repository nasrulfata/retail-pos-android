import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/inventory/domain/entities/inventory_entities.dart';
import 'package:retail_pos/features/inventory/presentation/providers/inventory_provider.dart';
import 'package:retail_pos/features/products/presentation/providers/products_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class InventoryPage extends ConsumerStatefulWidget {
  const InventoryPage({super.key});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage>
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
    final canAdjust =
        PermissionGuard.hasPermission(actor, PermissionCode.inventoryAdjust);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventory & Mutasi Stok'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/purchases'),
            icon: const Icon(Icons.shopping_bag_outlined),
            label: const Text('Pembelian'),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Mutasi Stok'),
            Tab(text: 'Stock Opname'),
          ],
        ),
      ),
      floatingActionButton: canAdjust
          ? FloatingActionButton.extended(
              onPressed: () {
                if (_tabController.index == 0) {
                  _showAdjustDialog();
                } else {
                  _showOpnameDialog();
                }
              },
              icon: const Icon(Icons.tune),
              label: Text(
                _tabController.index == 0 ? 'Penyesuaian' : 'Opname Baru',
              ),
            )
          : null,
      body: TabBarView(
        controller: _tabController,
        children: const [
          _MovementsTab(),
          _OpnamesTab(),
        ],
      ),
    );
  }

  Future<void> _showAdjustDialog() async {
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    final products =
        await ref.read(productRepositoryProvider).search(limit: 200);
    if (!mounted || products.isEmpty) return;

    var selected = products.first;
    var isIncrease = true;
    final qtyCtrl = TextEditingController(text: '1');
    final notesCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Penyesuaian Stok'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selected.id,
                  decoration: const InputDecoration(labelText: 'Produk'),
                  items: products
                      .map(
                        (p) => DropdownMenuItem(
                          value: p.id,
                          child: Text('${p.name} (Stok: ${p.stockQty})'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(
                        () => selected = products.firstWhere((p) => p.id == v),
                      );
                    }
                  },
                ),
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Stok Masuk (+)')),
                    ButtonSegment(value: false, label: Text('Stok Keluar (-)')),
                  ],
                  selected: {isIncrease},
                  onSelectionChanged: (s) =>
                      setState(() => isIncrease = s.first),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: qtyCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Jumlah'),
                  validator: (v) =>
                      (v == null || (double.tryParse(v) ?? 0) <= 0)
                          ? 'Harus > 0'
                          : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Alasan *'),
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
                  final rawQty = double.parse(qtyCtrl.text);
                  await ref.read(inventoryRepositoryProvider).adjustStock(
                        actor: actor,
                        productId: selected.id,
                        qtyChange: isIncrease ? rawQty : -rawQty,
                        notes: notesCtrl.text,
                      );
                  ref.invalidate(stockMovementsProvider);
                  ref.invalidate(productsListProvider);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } on AppFailure catch (e) {
                  if (mounted) {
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

  Future<void> _showOpnameDialog() async {
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    final products =
        await ref.read(productRepositoryProvider).search(limit: 200);
    if (!mounted || products.isEmpty) return;

    var selected = products.first;
    final physicalCtrl = TextEditingController(text: '${selected.stockQty}');
    final notesCtrl = TextEditingController();
    final items = <StockOpnameItemInput>[];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Stock Opname Baru'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selected.id,
                    decoration: const InputDecoration(labelText: 'Produk'),
                    items: products
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.id,
                            child: Text('${p.name} (Sistem: ${p.stockQty})'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        final found = products.firstWhere((p) => p.id == v);
                        setState(() {
                          selected = found;
                          physicalCtrl.text = '${found.stockQty}';
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: physicalCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Stok Fisik',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        onPressed: () {
                          final phys = double.tryParse(physicalCtrl.text) ?? -1;
                          if (phys < 0) return;
                          setState(() {
                            items.removeWhere((i) => i.productId == selected.id);
                            items.add(
                              StockOpnameItemInput(
                                productId: selected.id,
                                productName: selected.name,
                                systemQty: selected.stockQty,
                                physicalQty: phys,
                              ),
                            );
                          });
                        },
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...items.map(
                    (i) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(i.productName),
                      subtitle: Text(
                        'Sistem: ${i.systemQty} -> Fisik: ${i.physicalQty}',
                      ),
                      trailing: Text(
                        'Selisih: ${i.differenceQty >= 0 ? '+' : ''}${i.differenceQty}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color:
                              i.differenceQty == 0 ? Colors.green : Colors.orange,
                        ),
                      ),
                    ),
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
              onPressed: items.isEmpty
                  ? null
                  : () async {
                      try {
                        await ref.read(inventoryRepositoryProvider).createOpname(
                              actor: actor,
                              items: items,
                              notes: notesCtrl.text,
                            );
                        ref.invalidate(stockOpnamesProvider);
                        ref.invalidate(stockMovementsProvider);
                        ref.invalidate(productsListProvider);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } on AppFailure catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.message)),
                          );
                        }
                      }
                    },
              child: const Text('Simpan Opname'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MovementsTab extends ConsumerWidget {
  const _MovementsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movAsync = ref.watch(stockMovementsProvider);
    return movAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorStateView(message: err.toString()),
      data: (items) {
        if (items.isEmpty) {
          return const EmptyStateView(
            icon: Icons.swap_vert,
            title: 'Belum ada mutasi stok',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, idx) {
            final m = items[idx];
            final isIn = m.qtyChange >= 0;
            return Card(
              child: ListTile(
                leading: Icon(
                  isIn ? Icons.arrow_downward : Icons.arrow_upward,
                  color: isIn ? Colors.green : Colors.red,
                ),
                title: Text('${m.productName} (${m.movementType})'),
                subtitle: Text(
                  '${m.stockBefore} -> ${m.stockAfter} • ${m.notes}\n${DateTimeHelper.formatDateTime(m.createdAt)}',
                ),
                isThreeLine: true,
                trailing: Text(
                  '${isIn ? '+' : ''}${CurrencyFormatter.formatNumber(m.qtyChange)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isIn ? Colors.green : Colors.red,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _OpnamesTab extends ConsumerWidget {
  const _OpnamesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opnamesAsync = ref.watch(stockOpnamesProvider);
    return opnamesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorStateView(message: err.toString()),
      data: (items) {
        if (items.isEmpty) {
          return const EmptyStateView(
            icon: Icons.fact_check_outlined,
            title: 'Belum ada riwayat stock opname',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, idx) {
            final o = items[idx];
            return Card(
              child: ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: Text(o.opnameNumber),
                subtitle: Text(
                  '${o.itemsCount} produk • ${DateTimeHelper.formatDateTime(o.opnameAt)}',
                ),
                trailing: Chip(label: Text(o.status.toUpperCase())),
              ),
            );
          },
        );
      },
    );
  }
}
