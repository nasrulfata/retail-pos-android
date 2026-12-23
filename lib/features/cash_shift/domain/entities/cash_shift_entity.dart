import 'package:equatable/equatable.dart';

class CashShiftEntity extends Equatable {
  const CashShiftEntity({
    required this.id,
    required this.cashierId,
    required this.cashierName,
    required this.openingCash,
    required this.expectedCash,
    this.actualCash,
    this.differenceCash,
    required this.status,
    required this.openedAt,
    this.closedAt,
    required this.notes,
  });

  final String id;
  final String cashierId;
  final String cashierName;
  final int openingCash;
  final int expectedCash;
  final int? actualCash;
  final int? differenceCash;
  final String status; // open, closed
  final DateTime openedAt;
  final DateTime? closedAt;
  final String notes;

  bool get isOpen => status == 'open';

  @override
  List<Object?> get props => [
        id,
        cashierId,
        cashierName,
        openingCash,
        expectedCash,
        actualCash,
        differenceCash,
        status,
        openedAt,
        closedAt,
        notes,
      ];
}

class CashTransactionEntity extends Equatable {
  const CashTransactionEntity({
    required this.id,
    required this.shiftId,
    required this.type,
    required this.amount,
    required this.description,
    required this.userId,
    required this.createdAt,
  });

  final String id;
  final String shiftId;
  final String type; // cash_in, cash_out
  final int amount;
  final String description;
  final String userId;
  final DateTime createdAt;

  @override
  List<Object?> get props =>
      [id, shiftId, type, amount, description, userId, createdAt];
}

class ShiftSummaryEntity extends Equatable {
  const ShiftSummaryEntity({
    required this.shift,
    required this.cashSalesTotal,
    required this.nonCashSalesTotal,
    required this.cashInTotal,
    required this.cashOutTotal,
    required this.cashRefundTotal,
    required this.expectedCash,
    required this.transactionCount,
    required this.paymentBreakdown,
    required this.cashTransactions,
  });

  final CashShiftEntity shift;
  final int cashSalesTotal;
  final int nonCashSalesTotal;
  final int cashInTotal;
  final int cashOutTotal;
  final int cashRefundTotal;
  final int expectedCash;
  final int transactionCount;
  final Map<String, int> paymentBreakdown;
  final List<CashTransactionEntity> cashTransactions;

  /// Formula:
  /// Modal awal + Penerimaan tunai + Kas masuk - Kas keluar - Pengembalian tunai.
  static int calculateExpectedCash({
    required int openingCash,
    required int cashSalesTotal,
    required int cashInTotal,
    required int cashOutTotal,
    required int cashRefundTotal,
  }) {
    return openingCash +
        cashSalesTotal +
        cashInTotal -
        cashOutTotal -
        cashRefundTotal;
  }

  @override
  List<Object?> get props => [
        shift,
        cashSalesTotal,
        nonCashSalesTotal,
        cashInTotal,
        cashOutTotal,
        cashRefundTotal,
        expectedCash,
        transactionCount,
        paymentBreakdown,
        cashTransactions,
      ];
}
