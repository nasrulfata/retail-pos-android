import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/backup/domain/entities/backup_entities.dart';
import 'package:retail_pos/features/backup/presentation/pages/backup_page.dart';
import 'package:retail_pos/features/backup/presentation/providers/backup_provider.dart';
import 'package:retail_pos/features/settings/presentation/pages/audit_logs_page.dart';
import 'package:retail_pos/features/settings/presentation/pages/store_settings_page.dart';

void main() {
  testWidgets('StoreSettingsPage renders cleanly', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: StoreSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pengaturan Toko & Pembayaran'), findsOneWidget);
  });

  testWidgets('BackupPage renders cleanly', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          localBackupsProvider.overrideWith((ref) async => <BackupRecord>[]),
        ],
        child: const MaterialApp(home: BackupPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Backup & Restore Lokal'), findsOneWidget);
    expect(find.text('Backup Sekarang'), findsOneWidget);
  });

  testWidgets('AuditLogsPage renders cleanly', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: AuditLogsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Audit Log Aktivitas'), findsOneWidget);
  });
}
