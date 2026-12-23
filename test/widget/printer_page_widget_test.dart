import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/printer/presentation/pages/printer_settings_page.dart';

void main() {
  testWidgets('PrinterSettingsPage renders printer tabs and empty state',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: PrinterSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Printer Thermal ESC/POS'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Daftar Printer'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Antrean Cetak'), findsOneWidget);
    expect(find.text('Belum ada printer terdaftar'), findsOneWidget);
  });
}
