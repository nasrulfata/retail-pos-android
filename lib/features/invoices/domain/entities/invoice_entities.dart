import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

enum InvoiceStatus {
  paid('paid', 'Lunas'),
  unpaid('unpaid', 'Belum Lunas'),
  partial('partial', 'Sebagian Dibayar'),
  voided('voided', 'Dibatalkan'),
  returnedPartial('returned_partial', 'Diretur Sebagian'),
  returnedFull('returned_full', 'Diretur Seluruhnya');

  const InvoiceStatus(this.code, this.label);
  final String code;
  final String label;

  static InvoiceStatus fromCode(String code) {
    return InvoiceStatus.values.firstWhere(
      (s) => s.code == code,
      orElse: () => InvoiceStatus.paid,
    );
  }
}

class InvoiceStoreSnapshot extends Equatable {
  const InvoiceStoreSnapshot({
    required this.storeName,
    this.address = '',
    this.phone = '',
    this.email = '',
    this.logoPath,
    this.receiptFooter = 'Terima kasih\nSelamat berbelanja',
  });

  final String storeName;
  final String address;
  final String phone;
  final String email;
  final String? logoPath;
  final String receiptFooter;

  factory InvoiceStoreSnapshot.fromJsonString(
    String? raw, {
    required String fallbackName,
  }) {
    if (raw == null || raw.isEmpty) {
      return InvoiceStoreSnapshot(storeName: fallbackName);
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return InvoiceStoreSnapshot(
        storeName: (map['store_name'] as String?) ?? fallbackName,
        address: (map['address'] as String?) ?? '',
        phone: (map['phone'] as String?) ?? '',
        email: (map['email'] as String?) ?? '',
        logoPath: map['logo_path'] as String?,
        receiptFooter: (map['receipt_footer'] as String?) ??
            'Terima kasih\nSelamat berbelanja',
      );
    } catch (_) {
      return InvoiceStoreSnapshot(storeName: fallbackName);
    }
  }

  @override
  List<Object?> get props =>
      [storeName, address, phone, email, logoPath, receiptFooter];
}

class InvoiceCustomerSnapshot extends Equatable {
  const InvoiceCustomerSnapshot({
    required this.name,
    this.phone = '',
    this.address = '',
  });

  final String name;
  final String phone;
  final String address;

  factory InvoiceCustomerSnapshot.fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const InvoiceCustomerSnapshot(name: 'Pelanggan Umum');
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return InvoiceCustomerSnapshot(
        name: (map['name'] as String?) ?? 'Pelanggan Umum',
        phone: (map['phone'] as String?) ?? '',
        address: (map['address'] as String?) ?? '',
      );
    } catch (_) {
      return const InvoiceCustomerSnapshot(name: 'Pelanggan Umum');
    }
  }

  @override
  List<Object?> get props => [name, phone, address];
}

class InvoicePaymentInfoSnapshot extends Equatable {
  const InvoicePaymentInfoSnapshot({
    this.bankName = '',
    this.bankHolder = '',
    this.bankNumber = '',
    this.qrisLabel = '',
    this.qrisNote = '',
    this.qrisImagePath = '',
  });

  final String bankName;
  final String bankHolder;
  final String bankNumber;
  final String qrisLabel;
  final String qrisNote;
  final String qrisImagePath;

  bool get hasBankInfo =>
      bankName.isNotEmpty || bankHolder.isNotEmpty || bankNumber.isNotEmpty;

  bool get hasQrisInfo =>
      qrisLabel.isNotEmpty || qrisNote.isNotEmpty || qrisImagePath.isNotEmpty;

  factory InvoicePaymentInfoSnapshot.fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const InvoicePaymentInfoSnapshot();
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return InvoicePaymentInfoSnapshot(
        bankName: (map['bank_name'] as String?) ?? '',
        bankHolder: (map['bank_holder'] as String?) ?? '',
        bankNumber: (map['bank_number'] as String?) ?? '',
        qrisLabel: (map['qris_label'] as String?) ?? '',
        qrisNote: (map['qris_note'] as String?) ?? '',
        qrisImagePath: (map['qris_image_path'] as String?) ?? '',
      );
    } catch (_) {
      return const InvoicePaymentInfoSnapshot();
    }
  }

  @override
  List<Object?> get props => [
        bankName,
        bankHolder,
        bankNumber,
        qrisLabel,
        qrisNote,
        qrisImagePath,
      ];
}

class InvoiceEntity extends Equatable {
  const InvoiceEntity({
    required this.saleId,
    required this.invoiceNumber,
    required this.issuedAt,
    required this.cashierId,
    required this.cashierName,
    required this.status,
    required this.store,
    required this.customer,
    required this.paymentInfo,
    required this.items,
    required this.payments,
    required this.subtotal,
    required this.discountAmount,
    required this.taxAmount,
    required this.extraFee,
    required this.totalAmount,
    required this.paidAmount,
    required this.changeAmount,
    required this.notes,
  });

  final String saleId;
  final String invoiceNumber;
  final DateTime issuedAt;
  final String cashierId;
  final String cashierName;
  final InvoiceStatus status;
  final InvoiceStoreSnapshot store;
  final InvoiceCustomerSnapshot customer;
  final InvoicePaymentInfoSnapshot paymentInfo;
  final List<CartItem> items;
  final List<PaymentEntry> payments;
  final int subtotal;
  final int discountAmount;
  final int taxAmount;
  final int extraFee;
  final int totalAmount;
  final int paidAmount;
  final int changeAmount;
  final String notes;

  int get balanceDue {
    final rem = totalAmount - paidAmount;
    return rem > 0 ? rem : 0;
  }

  bool get usedTransfer =>
      payments.any((p) => p.method == PaymentMethod.transfer);

  bool get usedQris => payments.any((p) => p.method == PaymentMethod.qris);

  String get safeFileName =>
      'Invoice_${invoiceNumber.replaceAll('/', '-').replaceAll(' ', '_')}.pdf';

  SaleEntity toSaleEntity() => SaleEntity(
        id: saleId,
        invoiceNumber: invoiceNumber,
        cashierId: cashierId,
        status: status == InvoiceStatus.voided ? 'voided' : 'completed',
        subtotal: subtotal,
        discountAmount: discountAmount,
        taxAmount: taxAmount,
        extraFee: extraFee,
        totalAmount: totalAmount,
        paidAmount: paidAmount,
        changeAmount: changeAmount,
        notes: notes,
        completedAt: issuedAt,
        createdAt: issuedAt,
        items: items,
        payments: payments,
      );

  @override
  List<Object?> get props => [
        saleId,
        invoiceNumber,
        issuedAt,
        cashierId,
        cashierName,
        status,
        store,
        customer,
        paymentInfo,
        items,
        payments,
        subtotal,
        discountAmount,
        taxAmount,
        extraFee,
        totalAmount,
        paidAmount,
        changeAmount,
        notes,
      ];
}

class InvoiceFilter extends Equatable {
  const InvoiceFilter({
    this.query = '',
    this.status,
    this.dateRange,
  });

  final String query;
  final InvoiceStatus? status;
  final DateRangeFilter? dateRange;

  InvoiceFilter copyWith({
    String? query,
    InvoiceStatus? status,
    bool clearStatus = false,
    DateRangeFilter? dateRange,
    bool clearDateRange = false,
  }) {
    return InvoiceFilter(
      query: query ?? this.query,
      status: clearStatus ? null : (status ?? this.status),
      dateRange: clearDateRange ? null : (dateRange ?? this.dateRange),
    );
  }

  @override
  List<Object?> get props => [query, status, dateRange];
}
