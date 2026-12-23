import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/dashboard/data/repositories/local_dashboard_repository.dart';
import 'package:retail_pos/features/dashboard/domain/entities/dashboard_summary.dart';
import 'package:retail_pos/features/dashboard/domain/repositories/dashboard_repository.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  return LocalDashboardRepository(ref.watch(appDatabaseProvider));
});

final dashboardFilterProvider = StateProvider<DateRangeFilter>((ref) {
  return DateRangeFilter.fromPreset(DateFilterPreset.today);
});

final dashboardSummaryProvider = FutureProvider<DashboardSummary>((ref) {
  final filter = ref.watch(dashboardFilterProvider);
  return ref.watch(dashboardRepositoryProvider).getSummary(filter);
});
