import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/products/data/repositories/local_product_repository.dart';
import 'package:retail_pos/features/products/domain/entities/product_entity.dart';
import 'package:retail_pos/features/products/domain/repositories/product_repository.dart';
import 'package:retail_pos/features/products/infrastructure/product_import_export_service.dart';

final productRepositoryProvider = Provider<ProductRepository>((ref) {
  return LocalProductRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final productImportExportProvider = Provider<ProductImportExportService>((ref) {
  return ProductImportExportService();
});

final productSearchQueryProvider = StateProvider<String>((ref) => '');
final productCategoryFilterProvider = StateProvider<String?>((ref) => null);

final productsListProvider = FutureProvider<List<ProductEntity>>((ref) {
  final query = ref.watch(productSearchQueryProvider);
  final categoryId = ref.watch(productCategoryFilterProvider);
  return ref.watch(productRepositoryProvider).search(
        query: query,
        categoryId: categoryId,
        limit: 200,
      );
});
