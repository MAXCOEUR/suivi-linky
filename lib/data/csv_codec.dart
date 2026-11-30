import 'reading.dart';

/// Export / import texte des relevés (sauvegarde via le presse-papiers).
/// Format : date ISO 8601;index HC;index HP;note
class CsvCodec {
  static const header = 'date;hc_kwh;hp_kwh;note';

  static String encode(List<Reading> readings) {
    final b = StringBuffer()..writeln(header);
    for (final r in readings) {
      final note = (r.note ?? '').replaceAll(RegExp(r'[;\r\n]'), ' ');
      b.writeln('${r.at.toIso8601String()};${r.hc};${r.hp};$note');
    }
    return b.toString();
  }

  static List<Reading> decode(String text) {
    final out = <Reading>[];
    final lines = text.split(RegExp(r'\r?\n'));
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('date;')) continue;
      final parts = line.split(';');
      if (parts.length < 3) {
        throw FormatException('Ligne ${i + 1} invalide : "$line"');
      }
      final at = DateTime.tryParse(parts[0].trim());
      final hc = double.tryParse(parts[1].trim().replaceAll(',', '.'));
      final hp = double.tryParse(parts[2].trim().replaceAll(',', '.'));
      if (at == null || hc == null || hp == null) {
        throw FormatException('Ligne ${i + 1} invalide : "$line"');
      }
      final note = parts.length > 3 ? parts.sublist(3).join(' ').trim() : '';
      out.add(Reading(at: at, hc: hc, hp: hp, note: note.isEmpty ? null : note));
    }
    return out;
  }
}
