import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/cash_shift/data/repositories/local_cash_shift_repository.dart';
import 'package:retail_pos/features/cash_shift/domain/entities/cash_shift_entity.dart';
import 'package:retail_pos/features/cash_shift/domain/repositories/cash_shift_repository.dart';

final cashShiftRepositoryProvider = Provider<CashShiftRepository>((ref) {
  return LocalCashShiftRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final activeShiftProvider = FutureProvider<CashShiftEntity?>((ref) async {
  final user = ref.watch(authProvider).currentUser;
  if (user == null) return null;
  return ref.watch(cashShiftRepositoryProvider).getActiveShiftForCashier(user.id);
});

final activeShiftSummaryProvider =
    FutureProvider<ShiftSummaryEntity?>((ref) async {
  final activeShift = await ref.watch(activeShiftProvider.future);
  if (activeShift == null) return null;
  return ref.watch(cashShiftRepositoryProvider).getShiftSummary(activeShift.id);
});

final shiftHistoryProvider = FutureProvider<List<CashShiftEntity>>((ref) {
  return ref.watch(cashShiftRepositoryProvider).getShiftHistory();
});
