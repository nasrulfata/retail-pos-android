import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/categories/domain/entities/category_entity.dart';

abstract class CategoryRepository {
  Future<List<CategoryEntity>> getAll({bool activeOnly = false});

  Future<CategoryEntity> create({
    required UserEntity actor,
    required String name,
    String description = '',
  });

  Future<CategoryEntity> update({
    required UserEntity actor,
    required String id,
    required String name,
    String description = '',
    bool isActive = true,
  });

  Future<void> delete({
    required UserEntity actor,
    required String id,
  });
}
