import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/categories/data/repositories/local_category_repository.dart';
import 'package:retail_pos/features/categories/domain/entities/category_entity.dart';
import 'package:retail_pos/features/categories/domain/repositories/category_repository.dart';
import 'package:retail_pos/features/units/data/repositories/local_unit_repository.dart';
import 'package:retail_pos/features/units/domain/entities/unit_entity.dart';
import 'package:retail_pos/features/units/domain/repositories/unit_repository.dart';

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return LocalCategoryRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final categoriesListProvider = FutureProvider<List<CategoryEntity>>((ref) {
  return ref.watch(categoryRepositoryProvider).getAll();
});

final unitRepositoryProvider = Provider<UnitRepository>((ref) {
  return LocalUnitRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final unitsListProvider = FutureProvider<List<UnitEntity>>((ref) {
  return ref.watch(unitRepositoryProvider).getAll();
});
