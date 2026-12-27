import 'package:equatable/equatable.dart';

enum PaymentMethod {
  cash('cash', 'Tunai'),
  transfer('transfer', 'Transfer'),
  qris('qris', 'QRIS'),
  debit('debit', 'Debit'),
  credit('credit', 'Kredit'),
  ewallet('ewallet', 'E-Wallet');

  const PaymentMethod(this.code, this.label);
  final String code;
  final String label;

  static PaymentMethod fromCode(String code) {
    return PaymentMethod.values.firstWhere(
      (m) => m.code == code,
      orElse: () => PaymentMethod.cash,
    );
  }
}

class CartItem extends Equatable {
  const CartItem({
    required this.productId,
    this.variantId,
    required this.productName,
    required this.sku,
    this.barcode,
    required this.sellPrice,
    required this.costPrice,
    required this.qty,
    this.discountAmount = 0,
    this.taxAmount = 0,
    required this.availableStock,
  });

  final String productId;
  final String? variantId;
  final String productName;
  final String sku;
  final String? barcode;
  final int sellPrice;
  final int costPrice;
  final double qty;
  final int discountAmount;
  final int taxAmount;
  final double availableStock;

  int get grossTotal => (sellPrice * qty).round();

  int get lineTotal {
    final total = grossTotal - discountAmount + taxAmount;
    return total < 0 ? 0 : total;
  }

  CartItem copyWith({
    double? qty,
    int? discountAmount,
    int? taxAmount,
    int? sellPrice,
  }) {
    return CartItem(
      productId: productId,
      variantId: variantId,
      productName: productName,
      sku: sku,
      barcode: barcode,
      sellPrice: sellPrice ?? this.sellPrice,
      costPrice: costPrice,
      qty: qty ?? this.qty,
      discountAmount: discountAmount ?? this.discountAmount,
      taxAmount: taxAmount ?? this.taxAmount,
      availableStock: availableStock,
    );
  }

  @override
  List<Object?> get props => [
        productId,
        variantId,
        productName,
        sku,
        barcode,
        sellPrice,
        costPrice,
        qty,
        discountAmount,
        taxAmount,
        availableStock,
      ];
}

class PaymentEntry extends Equatable {
  const PaymentEntry({
    required this.method,
    required this.amount,
    this.referenceNo = '',
    this.bankAccountId,
    this.qrisConfigId,
  });

  final PaymentMethod method;
  final int amount;
  final String referenceNo;
  final String? bankAccountId;
  final String? qrisConfigId;

  @override
  List<Object?> get props => [
        method,
        amount,
        referenceNo,
        bankAccountId,
        qrisConfigId,
      ];
}

class PosTotals extends Equatable {
  const PosTotals({
    required this.subtotal,
    required this.itemDiscounts,
    required this.transactionDiscount,
    required this.taxAmount,
    required this.extraFee,
    required this.grandTotal,
    required this.totalPaid,
    required this.changeAmount,
  });

  final int subtotal;
  final int itemDiscounts;
  final int transactionDiscount;
  final int taxAmount;
  final int extraFee;
  final int grandTotal;
  final int totalPaid;
  final int changeAmount;

  factory PosTotals.calculate({
    required List<CartItem> items,
    int transactionDiscount = 0,
    int taxAmount = 0,
    int extraFee = 0,
    List<PaymentEntry> payments = const [],
  }) {
    var subtotal = 0;
    var itemDiscounts = 0;
    var itemTaxes = 0;

    for (final item in items) {
      subtotal += item.grossTotal;
      itemDiscounts += item.discountAmount;
      itemTaxes += item.taxAmount;
    }

    final totalDiscount = itemDiscounts + transactionDiscount;
    final totalTax = itemTaxes + taxAmount;
    final rawGrand = subtotal - totalDiscount + totalTax + extraFee;
    final grandTotal = rawGrand < 0 ? 0 : rawGrand;
    final totalPaid = payments.fold<int>(0, (sum, p) => sum + p.amount);
    final changeAmount = totalPaid > grandTotal ? totalPaid - grandTotal : 0;

    return PosTotals(
      subtotal: subtotal,
      itemDiscounts: itemDiscounts,
      transactionDiscount: transactionDiscount,
      taxAmount: totalTax,
      extraFee: extraFee,
      grandTotal: grandTotal,
      totalPaid: totalPaid,
      changeAmount: changeAmount,
    );
  }

  @override
  List<Object?> get props => [
        subtotal,
        itemDiscounts,
        transactionDiscount,
        taxAmount,
        extraFee,
        grandTotal,
        totalPaid,
        changeAmount,
      ];
}

class SaleEntity extends Equatable {
  const SaleEntity({
    required this.id,
    required this.invoiceNumber,
    this.shiftId,
    required this.cashierId,
    this.customerId,
    required this.status,
    required this.subtotal,
    required this.discountAmount,
    required this.taxAmount,
    required this.extraFee,
    required this.totalAmount,
    required this.paidAmount,
    required this.changeAmount,
    required this.notes,
    this.completedAt,
    required this.createdAt,
    this.items = const [],
    this.payments = const [],
  });

  final String id;
  final String invoiceNumber;
  final String? shiftId;
  final String cashierId;
  final String? customerId;
  final String status;
  final int subtotal;
  final int discountAmount;
  final int taxAmount;
  final int extraFee;
  final int totalAmount;
  final int paidAmount;
  final int changeAmount;
  final String notes;
  final DateTime? completedAt;
  final DateTime createdAt;
  final List<CartItem> items;
  final List<PaymentEntry> payments;

  @override
  List<Object?> get props => [
        id,
        invoiceNumber,
        shiftId,
        cashierId,
        customerId,
        status,
        subtotal,
        discountAmount,
        taxAmount,
        extraFee,
        totalAmount,
        paidAmount,
        changeAmount,
        notes,
        completedAt,
        createdAt,
        items,
        payments,
      ];
}
