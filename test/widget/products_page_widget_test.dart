import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/products/presentation/pages/products_page.dart';

void main() {
  testWidgets('ProductsPage renders search input and empty state',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(
          home: ProductsPage(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Master Produk'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Belum ada produk'), findsOneWidget);
  });
}
