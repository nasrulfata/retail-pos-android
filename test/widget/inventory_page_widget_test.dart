import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/inventory/presentation/pages/inventory_page.dart';
import 'package:retail_pos/features/purchases/presentation/pages/purchases_page.dart';
import 'package:retail_pos/features/returns/presentation/pages/returns_page.dart';

void main() {
  testWidgets('InventoryPage renders tabs and empty state', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: InventoryPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Inventory & Mutasi Stok'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Mutasi Stok'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Stock Opname'), findsOneWidget);
  });

  testWidgets('PurchasesPage and ReturnsPage render empty states',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: PurchasesPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pembelian (Stok Masuk)'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: ReturnsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retur & Void Transaksi'), findsOneWidget);
  });
}
