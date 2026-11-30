import 'package:intl/intl.dart';

final _kwh = NumberFormat('#,##0.0', 'fr_FR');
final _index = NumberFormat('#,##0.###', 'fr_FR');
final _eur = NumberFormat.currency(locale: 'fr_FR', symbol: '€');
final _pct = NumberFormat.percentPattern('fr_FR');

String fmtKwh(double v) => '${_kwh.format(v)} kWh';
String fmtIndex(double v) => _index.format(v);
String fmtEur(double v) => _eur.format(v);
String fmtPct(double v) => _pct.format(v);

String fmtDateTime(DateTime d) => DateFormat('EEE d MMM yyyy à HH:mm', 'fr_FR').format(d);
String fmtDate(DateTime d) => DateFormat('EEE d MMM yyyy', 'fr_FR').format(d);
String fmtDayShort(DateTime d) => DateFormat('d/MM', 'fr_FR').format(d);
String fmtMonth(DateTime d) => DateFormat('MMMM yyyy', 'fr_FR').format(d);
String fmtMonthShort(DateTime d) => DateFormat('MMM yy', 'fr_FR').format(d);

/// "il y a 3 h", "il y a 2 j"…
String fmtAgo(DateTime d, [DateTime? now]) {
  final diff = (now ?? DateTime.now()).difference(d);
  if (diff.inMinutes < 1) return "à l'instant";
  if (diff.inHours < 1) return 'il y a ${diff.inMinutes} min';
  if (diff.inDays < 1) return 'il y a ${diff.inHours} h';
  return 'il y a ${diff.inDays} j';
}

/// Lecture tolérante d'un nombre saisi ("12 345,6" ou "12345.6").
double? parseNumber(String s) =>
    double.tryParse(s.trim().replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.'));

String fmtDays(double d) {
  final r = (d * 10).round() / 10;
  final txt = r == r.roundToDouble() ? r.toInt().toString() : r.toString().replaceAll('.', ',');
  return '$txt j';
}

/// "+8 %", "−12 %"
String fmtChange(double c) {
  final p = (c * 100).round();
  return p > 0 ? '+$p %' : p < 0 ? '\u2212${-p} %' : '0 %';
}
