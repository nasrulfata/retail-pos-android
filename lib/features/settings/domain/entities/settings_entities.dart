import 'package:equatable/equatable.dart';

class StoreSettingsEntity extends Equatable {
  const StoreSettingsEntity({
    required this.storeName,
    required this.address,
    required this.phone,
    this.email = '',
    this.logoPath,
    required this.receiptHeader,
    required this.receiptFooter,
    required this.taxPercent,
    required this.allowNegativeStock,
    required this.autoLockMinutes,
    required this.bankAccountInfo,
    this.bankName = '',
    this.bankAccountHolder = '',
    this.bankAccountNumber = '',
    required this.qrisLabel,
    this.qrisNote = '',
    this.qrisImagePath,
    required this.autoBackupEnabled,
  });

  final String storeName;
  final String address;
  final String phone;
  final String email;
  final String? logoPath;
  final String receiptHeader;
  final String receiptFooter;
  final int taxPercent;
  final bool allowNegativeStock;
  final int autoLockMinutes;
  final String bankAccountInfo;
  final String bankName;
  final String bankAccountHolder;
  final String bankAccountNumber;
  final String qrisLabel;
  final String qrisNote;
  final String? qrisImagePath;
  final bool autoBackupEnabled;

  @override
  List<Object?> get props => [
        storeName,
        address,
        phone,
        email,
        logoPath,
        receiptHeader,
        receiptFooter,
        taxPercent,
        allowNegativeStock,
        autoLockMinutes,
        bankAccountInfo,
        bankName,
        bankAccountHolder,
        bankAccountNumber,
        qrisLabel,
        qrisNote,
        qrisImagePath,
        autoBackupEnabled,
      ];
}

class AuditLogItem extends Equatable {
  const AuditLogItem({
    required this.id,
    this.userId,
    required this.userName,
    required this.action,
    required this.entityType,
    required this.entityId,
    required this.detailsJson,
    required this.createdAt,
  });

  final String id;
  final String? userId;
  final String userName;
  final String action;
  final String entityType;
  final String entityId;
  final String detailsJson;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
        id,
        userId,
        userName,
        action,
        entityType,
        entityId,
        detailsJson,
        createdAt,
      ];
}
