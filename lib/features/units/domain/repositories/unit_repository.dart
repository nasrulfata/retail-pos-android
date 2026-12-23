import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/units/domain/entities/unit_entity.dart';

abstract class UnitRepository {
  Future<List<UnitEntity>> getAll({bool activeOnly = false});

  Future<UnitEntity> create({
    required UserEntity actor,
    required String code,
    required String name,
  });

  Future<UnitEntity> update({
    required UserEntity actor,
    required String id,
    required String code,
    required String name,
    bool isActive = true,
  });

  Future<void> delete({
    required UserEntity actor,
    required String id,
  });
}
