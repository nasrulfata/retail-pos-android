import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';

abstract class UserRepository {
  Future<List<UserEntity>> getAllUsers(UserEntity actor);

  Future<List<RoleEntity>> getAllRoles(UserEntity actor);

  Future<UserEntity> createUser({
    required UserEntity actor,
    required String username,
    required String fullName,
    required String roleId,
    required String password,
    String? pin,
  });

  Future<void> setUserActive({
    required UserEntity actor,
    required String targetUserId,
    required bool isActive,
  });
}
