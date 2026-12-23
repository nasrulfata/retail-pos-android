import 'package:equatable/equatable.dart';

class RoleEntity extends Equatable {
  const RoleEntity({
    required this.id,
    required this.code,
    required this.name,
    required this.description,
    required this.permissions,
  });

  final String id;
  final String code;
  final String name;
  final String description;
  final Set<String> permissions;

  @override
  List<Object?> get props => [id, code, name, description, permissions];
}

class UserEntity extends Equatable {
  const UserEntity({
    required this.id,
    required this.username,
    required this.fullName,
    required this.roleId,
    required this.roleCode,
    required this.roleName,
    required this.permissions,
    required this.isActive,
    required this.hasPin,
    this.lastLoginAt,
  });

  final String id;
  final String username;
  final String fullName;
  final String roleId;
  final String roleCode;
  final String roleName;
  final Set<String> permissions;
  final bool isActive;
  final bool hasPin;
  final DateTime? lastLoginAt;

  @override
  List<Object?> get props => [
        id,
        username,
        fullName,
        roleId,
        roleCode,
        roleName,
        permissions,
        isActive,
        hasPin,
        lastLoginAt,
      ];
}
