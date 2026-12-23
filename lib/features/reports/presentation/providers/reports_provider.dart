import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/services/core_providers.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/reports/data/repositories/local_report_repository.dart';
import 'package:retail_pos/features/reports/domain/entities/report_entities.dart';
import 'package:retail_pos/features/reports/domain/repositories/report_repository.dart';
import 'package:retail_pos/features/reports/infrastructure/report_export_service.dart';
import 'package:retail_pos/shared/models/date_filter.dart';

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  return LocalReportRepository(ref.watch(appDatabaseProvider));
});

final reportExportServiceProvider = Provider<ReportExportService>((ref) {
  return ReportExportService();
});

final reportFilterProvider = StateProvider<ReportFilter>((ref) {
  return ReportFilter(
    dateRange: DateRangeFilter.fromPreset(DateFilterPreset.thisMonth),
  );
});

final comprehensiveReportProvider =
    FutureProvider<ComprehensiveReportEntity?>((ref) async {
  final actor = ref.watch(authProvider).currentUser;
  if (actor == null) return null;
  final filter = ref.watch(reportFilterProvider);
  return ref
      .watch(reportRepositoryProvider)
      .generateReport(actor: actor, filter: filter);
});
