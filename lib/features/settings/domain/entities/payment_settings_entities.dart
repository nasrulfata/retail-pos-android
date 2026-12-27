import 'package:equatable/equatable.dart';

class PaymentMethodConfigEntity extends Equatable {
  const PaymentMethodConfigEntity({
    required this.id,
    required this.code,
    required this.name,
    required this.description,
    required this.iconName,
    required this.isActive,
    required this.sortOrder,
  });

  final String id;
  final String code;
  final String name;
  final String description;
  final String iconName;
  final bool isActive;
  final int sortOrder;

  @override
  List<Object?> get props =>
      [id, code, name, description, iconName, isActive, sortOrder];
}

class BankAccountEntity extends Equatable {
  const BankAccountEntity({
    required this.id,
    required this.bankName,
    required this.accountHolder,
    required this.accountNumber,
    required this.description,
    required this.isDefault,
    required this.isActive,
  });

  final String id;
  final String bankName;
  final String accountHolder;
  final String accountNumber;
  final String description;
  final bool isDefault;
  final bool isActive;

  String get displayLabel => '$bankName - $accountNumber ($accountHolder)';

  @override
  List<Object?> get props => [
        id,
        bankName,
        accountHolder,
        accountNumber,
        description,
        isDefault,
        isActive,
      ];
}

class QrisConfigEntity extends Equatable {
  const QrisConfigEntity({
    required this.id,
    required this.merchantName,
    required this.ownerName,
    this.imagePath,
    required this.description,
    required this.isDefault,
    required this.isActive,
  });

  final String id;
  final String merchantName;
  final String ownerName;
  final String? imagePath;
  final String description;
  final bool isDefault;
  final bool isActive;

  @override
  List<Object?> get props => [
        id,
        merchantName,
        ownerName,
        imagePath,
        description,
        isDefault,
        isActive,
      ];
}
