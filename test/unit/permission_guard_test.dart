import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/security/permission_guard.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';

void main() {
  const ownerUser = UserEntity(
    id: 'u-1',
    username: 'owner',
    fullName: 'Pemilik Toko',
    roleId: 'role-owner',
    roleCode: RoleCode.owner,
    roleName: 'Owner',
    permissions: {},
    isActive: true,
    hasPin: true,
  );

  const cashierUser = UserEntity(
    id: 'u-2',
    username: 'kasir1',
    fullName: 'Kasir Satu',
    roleId: 'role-cashier',
    roleCode: RoleCode.cashier,
    roleName: 'Kasir',
    permissions: {
      PermissionCode.dashboardView,
      PermissionCode.posAccess,
      PermissionCode.shiftManageOwn,
    },
    isActive: true,
    hasPin: true,
  );

  const inactiveUser = UserEntity(
    id: 'u-3',
    username: 'nonaktif',
    fullName: 'Kasir Nonaktif',
    roleId: 'role-cashier',
    roleCode: RoleCode.cashier,
    roleName: 'Kasir',
    permissions: {PermissionCode.posAccess},
    isActive: false,
    hasPin: false,
  );

  group('PermissionGuard', () {
    test('owner has access to every permission', () {
      for (final perm in PermissionCode.all) {
        expect(PermissionGuard.hasPermission(ownerUser, perm), isTrue);
        expect(() => PermissionGuard.require(ownerUser, perm), returnsNormally);
      }
    });

    test('cashier is allowed posAccess but denied usersManage', () {
      expect(
        PermissionGuard.hasPermission(cashierUser, PermissionCode.posAccess),
        isTrue,
      );
      expect(
        PermissionGuard.hasPermission(cashierUser, PermissionCode.usersManage),
        isFalse,
      );
      expect(
        () => PermissionGuard.require(cashierUser, PermissionCode.usersManage),
        throwsA(isA<PermissionDeniedFailure>()),
      );
    });

    test('inactive user is denied even with permission set', () {
      expect(
        PermissionGuard.hasPermission(inactiveUser, PermissionCode.posAccess),
        isFalse,
      );
      expect(
        () => PermissionGuard.require(inactiveUser, PermissionCode.posAccess),
        throwsA(isA<AuthenticationFailure>()),
      );
    });
  });
}
