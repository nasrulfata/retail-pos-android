import 'package:drift/drift.dart';

import 'auth_tables.dart';
import 'master_tables.dart';

@DataClassName('StockMovementRow')
@TableIndex(name: 'idx_stock_movements_product', columns: {#productId})
@TableIndex(name: 'idx_stock_movements_created', columns: {#createdAt})
class StockMovements extends Table {
  TextColumn get id => text()();
  TextColumn get productId => text().references(Products, #id)();
  TextColumn get variantId =>
      text().nullable().references(ProductVariants, #id)();
  TextColumn get movementType => text()();
  TextColumn get referenceType => text()();
  TextColumn get referenceId => text()();
  RealColumn get qtyChange => real()();
  RealColumn get stockBefore => real()();
  RealColumn get stockAfter => real()();
  IntColumn get costPrice => integer().withDefault(const Constant(0))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get userId => text().references(Users, #id)();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('StockOpnameRow')
class StockOpnames extends Table {
  TextColumn get id => text()();
  TextColumn get opnameNumber => text().unique()();
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get status => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get opnameAt => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('StockOpnameItemRow')
@TableIndex(name: 'idx_opname_items_opname', columns: {#opnameId})
class StockOpnameItems extends Table {
  TextColumn get id => text()();
  TextColumn get opnameId => text().references(StockOpnames, #id)();
  TextColumn get productId => text().references(Products, #id)();
  RealColumn get systemQty => real()();
  RealColumn get physicalQty => real()();
  RealColumn get differenceQty => real()();
  TextColumn get notes => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}
