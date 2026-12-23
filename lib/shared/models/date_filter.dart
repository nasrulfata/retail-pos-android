import 'package:retail_pos/core/utils/formatters.dart';

enum DateFilterPreset {
  today('Hari Ini'),
  yesterday('Kemarin'),
  thisWeek('Minggu Ini'),
  thisMonth('Bulan Ini'),
  custom('Custom');

  const DateFilterPreset(this.label);
  final String label;
}

class DateRangeFilter {
  const DateRangeFilter({
    required this.preset,
    required this.start,
    required this.end,
  });

  final DateFilterPreset preset;
  final DateTime start;
  final DateTime end;

  factory DateRangeFilter.fromPreset(
    DateFilterPreset preset, {
    DateTime? now,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final current = now ?? DateTime.now();
    switch (preset) {
      case DateFilterPreset.today:
        return DateRangeFilter(
          preset: preset,
          start: DateTimeHelper.startOfDay(current),
          end: DateTimeHelper.endOfDay(current),
        );
      case DateFilterPreset.yesterday:
        final y = current.subtract(const Duration(days: 1));
        return DateRangeFilter(
          preset: preset,
          start: DateTimeHelper.startOfDay(y),
          end: DateTimeHelper.endOfDay(y),
        );
      case DateFilterPreset.thisWeek:
        final monday = current.subtract(Duration(days: current.weekday - 1));
        return DateRangeFilter(
          preset: preset,
          start: DateTimeHelper.startOfDay(monday),
          end: DateTimeHelper.endOfDay(current),
        );
      case DateFilterPreset.thisMonth:
        final firstDay = DateTime(current.year, current.month, 1);
        return DateRangeFilter(
          preset: preset,
          start: DateTimeHelper.startOfDay(firstDay),
          end: DateTimeHelper.endOfDay(current),
        );
      case DateFilterPreset.custom:
        final s = customStart ?? current;
        final e = customEnd ?? current;
        return DateRangeFilter(
          preset: preset,
          start: DateTimeHelper.startOfDay(s),
          end: DateTimeHelper.endOfDay(e),
        );
    }
  }
}
