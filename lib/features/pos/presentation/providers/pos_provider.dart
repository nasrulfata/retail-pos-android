import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/cash_shift/presentation/providers/cash_shift_provider.dart';
import 'package:retail_pos/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:retail_pos/features/pos/data/repositories/local_pos_repository.dart';
import 'package:retail_pos/features/pos/domain/entities/pos_entities.dart';
import 'package:retail_pos/features/pos/domain/repositories/pos_repository.dart';
import 'package:retail_pos/features/products/domain/entities/product_entity.dart';
import 'package:retail_pos/features/products/presentation/providers/products_provider.dart';

final posRepositoryProvider = Provider<PosRepository>((ref) {
  return LocalPosRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final posSearchQueryProvider = StateProvider<String>((ref) => '');

final posCatalogProductsProvider = FutureProvider<List<ProductEntity>>((ref) {
  final q = ref.watch(posSearchQueryProvider);
  return ref
      .watch(productRepositoryProvider)
      .search(query: q, activeOnly: true, limit: 150);
});

final heldSalesProvider = FutureProvider<List<SaleEntity>>((ref) {
  return ref.watch(posRepositoryProvider).getHeldAndDraftSales();
});

class PosCartState {
  const PosCartState({
    this.items = const [],
    this.customerId = 'customer-general',
    this.customerName = 'Pelanggan Umum',
    this.transactionDiscount = 0,
    this.taxAmount = 0,
    this.extraFee = 0,
    this.notes = '',
    this.resumedSaleId,
    this.isSubmitting = false,
  });

  final List<CartItem> items;
  final String? customerId;
  final String customerName;
  final int transactionDiscount;
  final int taxAmount;
  final int extraFee;
  final String notes;
  final String? resumedSaleId;
  final bool isSubmitting;

  PosTotals get totals => PosTotals.calculate(
        items: items,
        transactionDiscount: transactionDiscount,
        taxAmount: taxAmount,
        extraFee: extraFee,
      );

  double get totalQty => items.fold<double>(0, (sum, i) => sum + i.qty);

  PosCartState copyWith({
    List<CartItem>? items,
    String? customerId,
    String? customerName,
    int? transactionDiscount,
    int? taxAmount,
    int? extraFee,
    String? notes,
    String? resumedSaleId,
    bool clearResumedSaleId = false,
    bool? isSubmitting,
  }) {
    return PosCartState(
      items: items ?? this.items,
      customerId: customerId ?? this.customerId,
      customerName: customerName ?? this.customerName,
      transactionDiscount: transactionDiscount ?? this.transactionDiscount,
      taxAmount: taxAmount ?? this.taxAmount,
      extraFee: extraFee ?? this.extraFee,
      notes: notes ?? this.notes,
      resumedSaleId:
          clearResumedSaleId ? null : (resumedSaleId ?? this.resumedSaleId),
      isSubmitting: isSubmitting ?? this.isSubmitting,
    );
  }
}

class PosCartNotifier extends StateNotifier<PosCartState> {
  PosCartNotifier(this._ref) : super(const PosCartState());

  final Ref _ref;

  void addProduct(ProductEntity product, {ProductVariantEntity? variant}) {
    if (!product.isActive) return;

    final variantId = variant?.id;
    final idx = state.items.indexWhere(
      (i) => i.productId == product.id && i.variantId == variantId,
    );

    if (idx >= 0) {
      final existing = state.items[idx];
      final updated = [...state.items];
      updated[idx] = existing.copyWith(qty: existing.qty + 1);
      state = state.copyWith(items: updated);
    } else {
      final newItem = CartItem(
        productId: product.id,
        variantId: variantId,
        productName: variant != null
            ? '${product.name} (${variant.name})'
            : product.name,
        sku: variant?.sku ?? product.sku,
        barcode: variant?.barcode ?? product.barcode,
        sellPrice: variant?.sellPrice ?? product.sellPrice,
        costPrice: variant?.costPrice ?? product.costPrice,
        qty: 1,
        availableStock: variant?.stockQty ?? product.stockQty,
      );
      state = state.copyWith(items: [...state.items, newItem]);
    }
  }

  void updateQty(int index, double newQty) {
    if (index < 0 || index >= state.items.length) return;
    if (newQty <= 0) {
      removeItem(index);
      return;
    }
    final updated = [...state.items];
    updated[index] = updated[index].copyWith(qty: newQty);
    state = state.copyWith(items: updated);
  }

  void updateItemDiscount(int index, int discount) {
    if (index < 0 || index >= state.items.length) return;
    final updated = [...state.items];
    updated[index] = updated[index].copyWith(
      discountAmount: discount < 0 ? 0 : discount,
    );
    state = state.copyWith(items: updated);
  }

  void removeItem(int index) {
    if (index < 0 || index >= state.items.length) return;
    final updated = [...state.items]..removeAt(index);
    state = state.copyWith(items: updated);
  }

  void setCustomer({required String? id, required String name}) {
    state = state.copyWith(customerId: id, customerName: name);
  }

  void setAdjustments({
    int? transactionDiscount,
    int? taxAmount,
    int? extraFee,
    String? notes,
  }) {
    state = state.copyWith(
      transactionDiscount: transactionDiscount,
      taxAmount: taxAmount,
      extraFee: extraFee,
      notes: notes,
    );
  }

  void resumeFromSale(SaleEntity sale, {String customerName = 'Pelanggan'}) {
    state = PosCartState(
      items: sale.items,
      customerId: sale.customerId ?? 'customer-general',
      customerName: customerName,
      transactionDiscount: 0,
      taxAmount: sale.taxAmount,
      extraFee: sale.extraFee,
      notes: sale.notes,
      resumedSaleId: sale.id,
    );
  }

  void clearCart() {
    state = const PosCartState();
  }

  Future<SaleEntity> checkout({
    required UserEntity actor,
    required String shiftId,
    required List<PaymentEntry> payments,
  }) async {
    if (state.isSubmitting) {
      throw const ValidationFailure('Transaksi sedang diproses...');
    }
    state = state.copyWith(isSubmitting: true);
    try {
      final sale = await _ref.read(posRepositoryProvider).checkout(
            actor: actor,
            shiftId: shiftId,
            customerId: state.customerId,
            items: state.items,
            payments: payments,
            transactionDiscount: state.transactionDiscount,
            taxAmount: state.taxAmount,
            extraFee: state.extraFee,
            notes: state.notes,
            resumeSaleId: state.resumedSaleId,
          );
      clearCart();
      _ref.invalidate(posCatalogProductsProvider);
      _ref.invalidate(productsListProvider);
      _ref.invalidate(heldSalesProvider);
      _ref.invalidate(activeShiftSummaryProvider);
      _ref.invalidate(dashboardSummaryProvider);
      return sale;
    } finally {
      state = state.copyWith(isSubmitting: false);
    }
  }

  Future<SaleEntity> holdOrDraft({
    required UserEntity actor,
    String? shiftId,
    required String status,
  }) async {
    if (state.isSubmitting) {
      throw const ValidationFailure('Sedang memproses...');
    }
    state = state.copyWith(isSubmitting: true);
    try {
      final sale = await _ref.read(posRepositoryProvider).saveHeldOrDraft(
            actor: actor,
            shiftId: shiftId,
            customerId: state.customerId,
            items: state.items,
            status: status,
            transactionDiscount: state.transactionDiscount,
            taxAmount: state.taxAmount,
            extraFee: state.extraFee,
            notes: state.notes,
            existingSaleId: state.resumedSaleId,
          );
      clearCart();
      _ref.invalidate(heldSalesProvider);
      return sale;
    } finally {
      state = state.copyWith(isSubmitting: false);
    }
  }
}

final posCartProvider =
    StateNotifierProvider<PosCartNotifier, PosCartState>((ref) {
  return PosCartNotifier(ref);
});
