import 'package:drift/drift.dart';

import 'auth_tables.dart';

@DataClassName('StoreSettingRow')
class StoreSettings extends Table {
  TextColumn get id => text()();
  TextColumn get storeName => text()();
  TextColumn get address => text().withDefault(const Constant(''))();
  TextColumn get phone => text().withDefault(const Constant(''))();
  TextColumn get receiptHeader => text().withDefault(const Constant(''))();
  TextColumn get receiptFooter =>
      text().withDefault(const Constant('Terima kasih\nSelamat berbelanja'))();
  TextColumn get logoPath => text().nullable()();
  IntColumn get taxPercent => integer().withDefault(const Constant(0))();
  BoolColumn get allowNegativeStock =>
      boolean().withDefault(const Constant(false))();
  IntColumn get autoLockMinutes => integer().withDefault(const Constant(15))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AppSettingRow')
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('PrinterRow')
class Printers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get connectionType => text()(); // bluetooth, usb, lan
  TextColumn get address => text()();
  IntColumn get port => integer().withDefault(const Constant(9100))();
  IntColumn get paperWidth => integer().withDefault(const Constant(58))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get autoCut => boolean().withDefault(const Constant(true))();
  TextColumn get encoding => text().withDefault(const Constant('CP437'))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PrintJobRow')
@TableIndex(name: 'idx_print_jobs_status', columns: {#status})
class PrintJobs extends Table {
  TextColumn get id => text()();
  TextColumn get printerId => text().nullable().references(Printers, #id)();
  TextColumn get referenceType => text()();
  TextColumn get referenceId => text()();
  TextColumn get payloadBase64 => text()();
  TextColumn get status => text()(); // pending, success, failed
  TextColumn get errorMessage => text().nullable()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AuditLogRow')
@TableIndex(name: 'idx_audit_logs_created', columns: {#createdAt})
@TableIndex(name: 'idx_audit_logs_user', columns: {#userId})
class AuditLogs extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().nullable().references(Users, #id)();
  TextColumn get action => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get detailsJson => text().withDefault(const Constant('{}'))();
  TextColumn get deviceId => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SyncOutboxRow')
@TableIndex(name: 'idx_sync_outbox_status', columns: {#status})
class SyncOutbox extends Table {
  TextColumn get id => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()(); // insert, update, delete
  TextColumn get payloadJson => text()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SchemaMigrationRow')
class SchemaMigrations extends Table {
  IntColumn get version => integer()();
  TextColumn get description => text()();
  IntColumn get appliedAt => integer()();

  @override
  Set<Column> get primaryKey => {version};
}

@DataClassName('PaymentMethodConfigRow')
class PaymentMethods extends Table {
  TextColumn get id => text()();
  TextColumn get code => text().unique()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get iconName => text().withDefault(const Constant('payments'))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PaymentBankAccountRow')
class PaymentBankAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get bankName => text()();
  TextColumn get accountHolder => text()();
  TextColumn get accountNumber => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PaymentQrisRow')
class PaymentQrisConfigs extends Table {
  TextColumn get id => text()();
  TextColumn get merchantName => text()();
  TextColumn get ownerName => text().withDefault(const Constant(''))();
  TextColumn get imagePath => text().nullable()();
  TextColumn get description => text().withDefault(const Constant(''))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
