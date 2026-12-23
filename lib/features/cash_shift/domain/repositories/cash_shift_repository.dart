import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/cash_shift/domain/entities/cash_shift_entity.dart';

abstract class CashShiftRepository {
  Future<CashShiftEntity?> getActiveShiftForCashier(String cashierId);

  Future<List<CashShiftEntity>> getShiftHistory({int limit = 50});

  Future<CashShiftEntity> openShift({
    required UserEntity actor,
    required int openingCash,
    String notes = '',
  });

  Future<void> addCashTransaction({
    required UserEntity actor,
    required String shiftId,
    required String type, // cash_in, cash_out
    required int amount,
    required String description,
  });

  Future<ShiftSummaryEntity> getShiftSummary(String shiftId);

  Future<CashShiftEntity> closeShift({
    required UserEntity actor,
    required String shiftId,
    required int actualCash,
    String notes = '',
  });
}
