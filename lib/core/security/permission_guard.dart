import 'package:retail_pos/core/constants/app_constants.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';

/// Enforces role-based access control at the business-logic layer.
abstract final class PermissionGuard {
  static bool hasPermission(UserEntity? user, String permissionCode) {
    if (user == null || !user.isActive) return false;
    if (user.roleCode == RoleCode.owner) return true;
    return user.permissions.contains(permissionCode);
  }

  static void require(UserEntity? user, String permissionCode) {
    if (user == null) {
      throw const AuthenticationFailure('Sesi pengguna tidak ditemukan.');
    }
    if (!user.isActive) {
      throw const AuthenticationFailure('Akun pengguna tidak aktif.');
    }
    if (!hasPermission(user, permissionCode)) {
      throw PermissionDeniedFailure(
        'Akses ditolak: izin "$permissionCode" diperlukan.',
      );
    }
  }
}
