import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/users/data/repositories/local_user_repository.dart';
import 'package:retail_pos/features/users/domain/repositories/user_repository.dart';

final userRepositoryProvider = Provider<UserRepository>((ref) {
  return LocalUserRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final usersListProvider = FutureProvider<List<UserEntity>>((ref) async {
  final actor = ref.watch(authProvider).currentUser;
  if (actor == null) return [];
  return ref.watch(userRepositoryProvider).getAllUsers(actor);
});

final rolesListProvider = FutureProvider<List<RoleEntity>>((ref) async {
  final actor = ref.watch(authProvider).currentUser;
  if (actor == null) return [];
  return ref.watch(userRepositoryProvider).getAllRoles(actor);
});
