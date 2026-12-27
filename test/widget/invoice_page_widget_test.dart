import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/database/app_database.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/invoices/domain/entities/invoice_entities.dart';
import 'package:retail_pos/features/invoices/presentation/pages/invoice_history_page.dart';
import 'package:retail_pos/features/invoices/presentation/pages/invoice_preview_page.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';

void main() {
  testWidgets('InvoiceHistoryPage renders search and status chips',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: InvoiceHistoryPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Riwayat Invoice'), findsOneWidget);
    expect(find.text('Lunas'), findsOneWidget);
  });

  testWidgets('InvoicePreviewPage renders full invoice document',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final invoice = InvoiceEntity(
      saleId: 's-1',
      invoiceNumber: 'INV/2026/12/000001',
      issuedAt: DateTime(2026, 12, 27, 14, 30),
      cashierId: 'u-1',
      cashierName: 'Admin',
      status: InvoiceStatus.paid,
      store: const InvoiceStoreSnapshot(
        storeName: 'Toko Retail Sejahtera',
        address: 'Jl. Merdeka 1',
        phone: '08123456',
      ),
      customer: const InvoiceCustomerSnapshot(name: 'Pelanggan Umum'),
      paymentInfo: const InvoicePaymentInfoSnapshot(),
      items: const [
        CartItem(
          productId: 'p-1',
          productName: 'Gula Pasir 1kg',
          sku: 'GL-1',
          sellPrice: 17000,
          costPrice: 14000,
          qty: 2,
          availableStock: 10,
        ),
      ],
      payments: const [
        PaymentEntry(method: PaymentMethod.cash, amount: 50000),
      ],
      subtotal: 34000,
      discountAmount: 0,
      taxAmount: 0,
      extraFee: 0,
      totalAmount: 34000,
      paidAmount: 50000,
      changeAmount: 16000,
      notes: '',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: InvoicePreviewPage(
            saleId: 's-1',
            initialInvoice: invoice,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('INVOICE'), findsOneWidget);
    expect(find.text('INV/2026/12/000001'), findsOneWidget);
    expect(find.text('Toko Retail Sejahtera'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Download PDF'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('Bagikan Invoice'), findsOneWidget);
  });
}
