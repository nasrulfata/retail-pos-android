import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';

abstract class AuthRepository {
  Future<bool> hasAnyUser();

  Future<UserEntity> setupInitialOwner({
    required String storeName,
    required String fullName,
    required String username,
    required String password,
    required String pin,
  });

  Future<UserEntity> loginWithPassword({
    required String username,
    required String password,
  });

  Future<UserEntity> loginWithPin({
    required String username,
    required String pin,
  });

  Future<UserEntity?> restoreActiveSession();

  Future<void> lockActiveSession();

  Future<UserEntity> unlockWithPin({
    required String userId,
    required String pin,
  });

  Future<void> changePassword({
    required String userId,
    required String currentPassword,
    required String newPassword,
  });

  Future<void> changePin({
    required String userId,
    required String currentPassword,
    required String newPin,
  });

  Future<void> logout(String userId);
}
