import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/reports/presentation/pages/reports_page.dart';

void main() {
  testWidgets('ReportsPage renders header and date filter chips',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: ReportsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Laporan & Analitik'), findsOneWidget);
    expect(find.text('Hari Ini'), findsOneWidget);
    expect(find.text('Bulan Ini'), findsOneWidget);
  });
}
