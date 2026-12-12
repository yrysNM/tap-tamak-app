import 'package:intl/intl.dart';

final _money = NumberFormat.decimalPattern('ru');

/// `12 500 ₸`
String formatTenge(num value) => '${_money.format(value.round())} ₸';

/// `5 дек • 14:30` style date with localized month names.
String formatOrderDate(DateTime? d, String locale) {
  if (d == null) return '';
  final local = d.toLocal();
  return '${DateFormat('d MMM', locale).format(local)} • ${DateFormat('HH:mm').format(local)}';
}

/// `04:59`
String formatCountdown(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Menus are keyed by UTC calendar date on the backend.
String todayYmd() => DateFormat('yyyy-MM-dd').format(DateTime.now().toUtc());

String ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
