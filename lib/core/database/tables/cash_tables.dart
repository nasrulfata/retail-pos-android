import 'package:drift/drift.dart';

import 'auth_tables.dart';

@DataClassName('CashShiftRow')
@TableIndex(name: 'idx_cash_shifts_cashier', columns: {#cashierId})
@TableIndex(name: 'idx_cash_shifts_status', columns: {#status})
class CashShifts extends Table {
  TextColumn get id => text()();
  TextColumn get cashierId => text().references(Users, #id)();
  TextColumn get deviceId => text().withDefault(const Constant(''))();
  IntColumn get openingCash => integer().withDefault(const Constant(0))();
  IntColumn get expectedCash => integer().withDefault(const Constant(0))();
  IntColumn get actualCash => integer().nullable()();
  IntColumn get differenceCash => integer().nullable()();
  TextColumn get status => text()(); // open, closed
  IntColumn get openedAt => integer()();
  IntColumn get closedAt => integer().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CashTransactionRow')
@TableIndex(name: 'idx_cash_tx_shift', columns: {#shiftId})
class CashTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get shiftId => text().references(CashShifts, #id)();
  TextColumn get type => text()(); // cash_in, cash_out
  IntColumn get amount => integer()();
  TextColumn get description => text()();
  TextColumn get userId => text().references(Users, #id)();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ExpenseRow')
@TableIndex(name: 'idx_expenses_spent_at', columns: {#spentAt})
class Expenses extends Table {
  TextColumn get id => text()();
  TextColumn get shiftId => text().nullable().references(CashShifts, #id)();
  TextColumn get category => text()();
  IntColumn get amount => integer()();
  TextColumn get description => text()();
  TextColumn get userId => text().references(Users, #id)();
  IntColumn get spentAt => integer()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}
