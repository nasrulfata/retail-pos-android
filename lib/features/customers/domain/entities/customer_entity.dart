import 'package:equatable/equatable.dart';

class CustomerEntity extends Equatable {
  const CustomerEntity({
    required this.id,
    required this.code,
    required this.name,
    required this.phone,
    required this.address,
    required this.notes,
    required this.isGeneral,
    this.transactionCount = 0,
    this.totalSpent = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String code;
  final String name;
  final String phone;
  final String address;
  final String notes;
  final bool isGeneral;
  final int transactionCount;
  final int totalSpent;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  List<Object?> get props => [
        id,
        code,
        name,
        phone,
        address,
        notes,
        isGeneral,
        transactionCount,
        totalSpent,
        createdAt,
        updatedAt,
      ];
}
