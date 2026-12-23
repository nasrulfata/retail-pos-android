import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/cash_shift/presentation/pages/shift_page.dart';
import 'package:retail_pos/features/pos/presentation/pages/pos_page.dart';

void main() {
  testWidgets('PosPage renders catalog search and empty cart', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: PosPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kasir (POS)'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('ShiftPage renders shift status and history section',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: ShiftPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shift Kasir'), findsOneWidget);
    expect(find.text('Riwayat Shift'), findsOneWidget);
  });
}
