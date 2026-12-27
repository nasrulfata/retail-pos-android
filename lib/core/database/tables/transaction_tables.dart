import 'package:drift/drift.dart';

import 'auth_tables.dart';
import 'cash_tables.dart';
import 'master_tables.dart';

@DataClassName('SaleRow')
@TableIndex(name: 'idx_sales_completed_at', columns: {#completedAt})
@TableIndex(name: 'idx_sales_status', columns: {#status})
@TableIndex(name: 'idx_sales_cashier', columns: {#cashierId})
class Sales extends Table {
  TextColumn get id => text()();
  TextColumn get invoiceNumber => text().unique()();
  TextColumn get shiftId => text().nullable().references(CashShifts, #id)();
  TextColumn get cashierId => text().references(Users, #id)();
  TextColumn get customerId =>
      text().nullable().references(Customers, #id)();
  TextColumn get status => text()(); // draft, held, completed, voided
  IntColumn get subtotal => integer().withDefault(const Constant(0))();
  IntColumn get discountAmount => integer().withDefault(const Constant(0))();
  IntColumn get taxAmount => integer().withDefault(const Constant(0))();
  IntColumn get extraFee => integer().withDefault(const Constant(0))();
  IntColumn get totalAmount => integer().withDefault(const Constant(0))();
  IntColumn get paidAmount => integer().withDefault(const Constant(0))();
  IntColumn get changeAmount => integer().withDefault(const Constant(0))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get completedAt => integer().nullable()();
  IntColumn get invoiceGeneratedAt => integer().nullable()();
  TextColumn get invoiceStatus => text().withDefault(const Constant('paid'))();
  TextColumn get storeSnapshotJson => text().nullable()();
  TextColumn get paymentInfoSnapshotJson => text().nullable()();
  TextColumn get customerSnapshotJson => text().nullable()();
  TextColumn get cashierNameSnapshot => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  TextColumn get deviceId => text().withDefault(const Constant(''))();
  TextColumn get sourceDeviceId => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SaleItemRow')
@TableIndex(name: 'idx_sale_items_sale', columns: {#saleId})
class SaleItems extends Table {
  TextColumn get id => text()();
  TextColumn get saleId => text().references(Sales, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get variantId =>
      text().nullable().references(ProductVariants, #id)();

  // Historical snapshot fields
  TextColumn get productName => text()();
  TextColumn get sku => text()();
  TextColumn get barcode => text().nullable()();
  IntColumn get sellPrice => integer()();
  IntColumn get costPrice => integer()();

  RealColumn get qty => real()();
  IntColumn get discountAmount => integer().withDefault(const Constant(0))();
  IntColumn get taxAmount => integer().withDefault(const Constant(0))();
  IntColumn get lineTotal => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SalePaymentRow')
@TableIndex(name: 'idx_sale_payments_sale', columns: {#saleId})
class SalePayments extends Table {
  TextColumn get id => text()();
  TextColumn get saleId => text().references(Sales, #id)();
  TextColumn get method => text()(); // cash, transfer, qris, debit, credit, ewallet
  IntColumn get amount => integer()();
  TextColumn get referenceNo => text().withDefault(const Constant(''))();
  IntColumn get paidAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PurchaseRow')
@TableIndex(name: 'idx_purchases_date', columns: {#purchasedAt})
class Purchases extends Table {
  TextColumn get id => text()();
  TextColumn get purchaseNumber => text().unique()();
  TextColumn get supplierId => text().references(Suppliers, #id)();
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get status => text()();
  IntColumn get subtotal => integer().withDefault(const Constant(0))();
  IntColumn get discountAmount => integer().withDefault(const Constant(0))();
  IntColumn get totalAmount => integer().withDefault(const Constant(0))();
  IntColumn get paidAmount => integer().withDefault(const Constant(0))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get purchasedAt => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  TextColumn get deviceId => text().withDefault(const Constant(''))();
  TextColumn get sourceDeviceId => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PurchaseItemRow')
@TableIndex(name: 'idx_purchase_items_purchase', columns: {#purchaseId})
class PurchaseItems extends Table {
  TextColumn get id => text()();
  TextColumn get purchaseId => text().references(Purchases, #id)();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get variantId =>
      text().nullable().references(ProductVariants, #id)();
  TextColumn get productName => text()();
  TextColumn get sku => text()();
  RealColumn get qty => real()();
  IntColumn get buyPrice => integer()();
  IntColumn get discountAmount => integer().withDefault(const Constant(0))();
  IntColumn get lineTotal => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ReturnRow')
@TableIndex(name: 'idx_returns_sale', columns: {#saleId})
class Returns extends Table {
  TextColumn get id => text()();
  TextColumn get returnNumber => text().unique()();
  TextColumn get saleId => text().references(Sales, #id)();
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get reason => text()();
  IntColumn get refundAmount => integer()();
  TextColumn get refundMethod => text()();
  IntColumn get returnedAt => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  TextColumn get deviceId => text().withDefault(const Constant(''))();
  TextColumn get sourceDeviceId => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ReturnItemRow')
@TableIndex(name: 'idx_return_items_return', columns: {#returnId})
class ReturnItems extends Table {
  TextColumn get id => text()();
  TextColumn get returnId => text().references(Returns, #id)();
  TextColumn get saleItemId => text().references(SaleItems, #id)();
  TextColumn get productId => text().references(Products, #id)();
  RealColumn get qty => real()();
  TextColumn get condition => text()(); // good, damaged
  BoolColumn get restocked => boolean().withDefault(const Constant(false))();
  IntColumn get refundAmount => integer()();

  @override
  Set<Column> get primaryKey => {id};
}
