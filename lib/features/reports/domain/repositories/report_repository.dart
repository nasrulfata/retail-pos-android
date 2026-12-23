import 'package:retail_pos/features/auth/domain/entities/user_entity.dart';
import 'package:retail_pos/features/reports/domain/entities/report_entities.dart';

abstract class ReportRepository {
  Future<ComprehensiveReportEntity> generateReport({
    required UserEntity actor,
    required ReportFilter filter,
  });
}
