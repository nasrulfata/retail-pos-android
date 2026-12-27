import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/invoices/data/repositories/local_invoice_repository.dart';
import 'package:retail_pos/features/invoices/domain/entities/invoice_entities.dart';
import 'package:retail_pos/features/invoices/domain/repositories/invoice_repository.dart';
import 'package:retail_pos/features/invoices/infrastructure/invoice_pdf_service.dart';

final invoiceRepositoryProvider = Provider<InvoiceRepository>((ref) {
  return LocalInvoiceRepository(ref.watch(appDatabaseProvider));
});

final invoicePdfServiceProvider = Provider<InvoicePdfService>((ref) {
  return InvoicePdfService();
});

final invoiceFilterProvider = StateProvider<InvoiceFilter>((ref) {
  return const InvoiceFilter();
});

final invoiceHistoryProvider = FutureProvider<List<InvoiceEntity>>((ref) async {
  final actor = ref.watch(authProvider).currentUser;
  if (actor == null) return [];
  final filter = ref.watch(invoiceFilterProvider);
  return ref
      .watch(invoiceRepositoryProvider)
      .searchInvoices(actor: actor, filter: filter);
});

final invoiceDetailProvider =
    FutureProvider.family<InvoiceEntity?, String>((ref, saleId) async {
  final actor = ref.watch(authProvider).currentUser;
  if (actor == null) return null;
  return ref
      .watch(invoiceRepositoryProvider)
      .getInvoiceBySaleId(actor: actor, saleId: saleId);
});
