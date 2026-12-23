import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/returns/data/repositories/local_return_repository.dart';
import 'package:retail_pos/features/returns/domain/entities/return_entities.dart';
import 'package:retail_pos/features/returns/domain/repositories/return_repository.dart';

final returnRepositoryProvider = Provider<ReturnRepository>((ref) {
  return LocalReturnRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final returnsListProvider = FutureProvider<List<SalesReturnEntity>>((ref) {
  return ref.watch(returnRepositoryProvider).getReturns();
});
