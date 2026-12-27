import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/cash_shift/presentation/providers/cash_shift_provider.dart';
import 'package:retail_pos/features/main_menu/presentation/pages/main_menu_page.dart';
import 'package:retail_pos/features/main_menu/presentation/providers/main_menu_provider.dart';
import 'package:retail_pos/features/settings/domain/entities/settings_entities.dart';
import 'package:retail_pos/features/settings/presentation/providers/settings_provider.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  testWidgets('MainMenuPage renders store info, notifications, shift card, and Menu Utama grid',
      (tester) async {
    final owner = UserEntity(
      id: 'u1',
      fullName: 'Budi Owner',
      username: 'owner',
      roleId: 'r1',
      roleCode: RoleCode.owner,
      roleName: 'Owner',
      isActive: true,
      permissions: const {
        PermissionCode.posAccess,
        PermissionCode.productsView,
        PermissionCode.categoriesManage,
        PermissionCode.inventoryView,
        PermissionCode.customersManage,
        PermissionCode.suppliersManage,
        PermissionCode.purchasesManage,
        PermissionCode.returnsManage,
        PermissionCode.reportsView,
        PermissionCode.printerManage,
        PermissionCode.settingsManage,
        PermissionCode.usersManage,
        PermissionCode.backupRestore,
        PermissionCode.shiftManageOwn,
      },
      createdAt: DateTime(2026),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (ref) => AuthNotifierStub(owner),
          ),
          storeSettingsProvider.overrideWith(
            (ref) async => const StoreSettingsEntity(
              id: AppConstants.defaultStoreId,
              storeName: 'Toko KasGo Jaya',
              address: 'Jl. Merdeka No. 10',
              phone: '08123456789',
              receiptHeader: '',
              receiptFooter: 'Terima kasih',
              taxPercent: 0,
              allowNegativeStock: false,
              autoLockMinutes: 15,
              autoBackupEnabled: false,
            ),
          ),
          activeShiftProvider.overrideWith((ref) async => null),
          mainMenuOverviewProvider.overrideWith(
            (ref) async => const MainMenuOverview(
              todaySales: 350000,
              todayTransactions: 5,
              lowStockCount: 2,
              todayExpenses: 25000,
              heldSalesCount: 1,
              hasBackup: false,
            ),
          ),
        ],
        child: const MaterialApp(
          home: MainMenuPage(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Toko KasGo Jaya'), findsOneWidget);
    expect(find.text('Budi Owner'), findsOneWidget);
    expect(find.text('Notifikasi Sistem'), findsOneWidget);
    expect(find.text('Shift Kasir Belum Dibuka'), findsOneWidget);
    expect(find.text('Menu Utama'), findsOneWidget);
    expect(find.text('Kasir'), findsOneWidget);
    expect(find.text('Pembayaran'), findsOneWidget);
  });
}

class AuthNotifierStub extends StateNotifier<AuthState> implements AuthNotifier {
  AuthNotifierStub(UserEntity user)
      : super(
          AuthState(
            status: AuthStatus.authenticated,
            currentUser: user,
          ),
        );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
