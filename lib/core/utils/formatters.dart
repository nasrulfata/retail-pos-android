import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

abstract final class AppUuid {
  static const Uuid _uuid = Uuid();

  static String generate() => _uuid.v4();
}

abstract final class CurrencyFormatter {
  static final NumberFormat _idrFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final NumberFormat _numberFormat =
      NumberFormat.decimalPattern('id_ID');

  static String formatIdr(int amount) => _idrFormat.format(amount);

  static String formatNumber(num value) => _numberFormat.format(value);
}

abstract final class DateTimeHelper {
  static int nowMillis() => DateTime.now().millisecondsSinceEpoch;

  static DateTime startOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static DateTime endOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day, 23, 59, 59, 999);

  static String formatDate(DateTime date) =>
      DateFormat('dd/MM/yyyy', 'id_ID').format(date);

  static String formatDateTime(DateTime date) =>
      DateFormat('dd/MM/yyyy HH:mm', 'id_ID').format(date);
}
