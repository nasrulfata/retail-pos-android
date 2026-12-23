import 'package:retail_pos/features/dashboard/domain/entities/dashboard_summary.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

abstract class DashboardRepository {
  Future<DashboardSummary> getSummary(DateRangeFilter filter);
}
