import 'package:drift/drift.dart';

@DataClassName('RoleRow')
class Roles extends Table {
  TextColumn get id => text()();
  TextColumn get code => text().unique()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  BoolColumn get isSystem => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PermissionRow')
class Permissions extends Table {
  TextColumn get id => text()();
  TextColumn get code => text().unique()();
  TextColumn get module => text()();
  TextColumn get description => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RolePermissionRow')
@TableIndex(name: 'idx_role_permissions_role', columns: {#roleId})
class RolePermissions extends Table {
  TextColumn get id => text()();
  TextColumn get roleId => text().references(Roles, #id)();
  TextColumn get permissionId => text().references(Permissions, #id)();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {roleId, permissionId},
      ];
}

@DataClassName('UserRow')
@TableIndex(name: 'idx_users_username', columns: {#username})
@TableIndex(name: 'idx_users_role', columns: {#roleId})
class Users extends Table {
  TextColumn get id => text()();
  TextColumn get username => text().unique()();
  TextColumn get fullName => text()();
  TextColumn get roleId => text().references(Roles, #id)();
  TextColumn get passwordHash => text()();
  TextColumn get pinHash => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get lastLoginAt => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  TextColumn get deviceId => text().withDefault(const Constant(''))();
  TextColumn get sourceDeviceId => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('UserSessionRow')
@TableIndex(name: 'idx_user_sessions_user', columns: {#userId})
class UserSessions extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get deviceId => text()();
  TextColumn get loginMethod => text()();
  IntColumn get startedAt => integer()();
  IntColumn get endedAt => integer().nullable()();
  BoolColumn get isLocked => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}
