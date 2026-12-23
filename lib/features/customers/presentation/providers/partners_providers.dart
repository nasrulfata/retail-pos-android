import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/customers/data/repositories/local_customer_repository.dart';
import 'package:retail_pos/features/customers/domain/entities/customer_entity.dart';
import 'package:retail_pos/features/customers/domain/repositories/customer_repository.dart';
import 'package:retail_pos/features/suppliers/data/repositories/local_supplier_repository.dart';
import 'package:retail_pos/features/suppliers/domain/entities/supplier_entity.dart';
import 'package:retail_pos/features/suppliers/domain/repositories/supplier_repository.dart';

final customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  return LocalCustomerRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final customerQueryProvider = StateProvider<String>((ref) => '');

final customersListProvider = FutureProvider<List<CustomerEntity>>((ref) {
  final q = ref.watch(customerQueryProvider);
  return ref.watch(customerRepositoryProvider).search(query: q);
});

final supplierRepositoryProvider = Provider<SupplierRepository>((ref) {
  return LocalSupplierRepository(
    db: ref.watch(appDatabaseProvider),
    deviceIdService: ref.watch(deviceIdServiceProvider),
    auditLogService: ref.watch(auditLogServiceProvider),
  );
});

final supplierQueryProvider = StateProvider<String>((ref) => '');

final suppliersListProvider = FutureProvider<List<SupplierEntity>>((ref) {
  final q = ref.watch(supplierQueryProvider);
  return ref.watch(supplierRepositoryProvider).search(query: q);
});
