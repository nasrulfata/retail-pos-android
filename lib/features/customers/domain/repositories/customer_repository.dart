import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/customers/domain/entities/customer_entity.dart';

abstract class CustomerRepository {
  Future<List<CustomerEntity>> search({String query = ''});

  Future<CustomerEntity> create({
    required UserEntity actor,
    required String code,
    required String name,
    String phone = '',
    String address = '',
    String notes = '',
  });

  Future<CustomerEntity> update({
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
