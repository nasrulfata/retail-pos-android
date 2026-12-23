import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/suppliers/domain/entities/supplier_entity.dart';

abstract class SupplierRepository {
  Future<List<SupplierEntity>> search({String query = ''});

  Future<SupplierEntity> create({
    required UserEntity actor,
    required String code,
    required String name,
    String phone = '',
    String address = '',
    String notes = '',
  });

  Future<SupplierEntity> update({
    required UserEntity actor,
    required String id,
    required String code,
    required String name,
    String phone = '',
    String address = '',
    String notes = '',
  });

  Future<void> delete({
    required UserEntity actor,
    required String id,
  });
}
