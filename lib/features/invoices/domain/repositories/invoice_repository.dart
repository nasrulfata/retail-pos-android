import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/invoices/domain/entities/invoice_entities.dart';

abstract class InvoiceRepository {
  Future<InvoiceEntity?> getInvoiceBySaleId({
    required UserEntity actor,
    required String saleId,
  });

  Future<List<InvoiceEntity>> searchInvoices({
    required UserEntity actor,
    required InvoiceFilter filter,
    int limit = 100,
  });
}
