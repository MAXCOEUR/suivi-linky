import '../data/reading.dart';

/// Consommation (kWh) sur une période, séparée HC / HP.
class Consumption {
  final double hc;
  final double hp;
  const Consumption(this.hc, this.hp);
  static const zero = Consumption(0, 0);

  double get total => hc + hp;

  /// Part des heures creuses dans le total (0..1), ou null si total nul.
  double? get hcShare => total > 0 ? hc / total : null;

  Consumption operator +(Consumption o) => Consumption(hc + o.hc, hp + o.hp);
  Consumption operator /(num d) => Consumption(hc / d, hp / d);
  Consumption operator *(num d) => Consumption(hc * d, hp * d);
}

/// Consommation d'une journée calendaire (minuit à minuit, heure locale).
class DailyConsumption {
  final DateTime day;
  final Consumption value;

  /// true si aucun relevé n'a été fait ce jour-là (jour « oublié ») : la
  /// valeur est alors la moyenne lissée entre les relevés qui l'entourent.
  final bool estimated;

  const DailyConsumption(this.day, this.value, {required this.estimated});
}

/// Agrégat sur une période (semaine, mois…).
class PeriodConsumption {
  final DateTime start;
  final DateTime end; // exclusif
  final Consumption total;

  /// Nombre de jours de la période couverts par des relevés.
  final int coveredDays;

  /// Nombre de jours de la période calculés par interpolation.
  final int estimatedDays;

  const PeriodConsumption({
    required this.start,
    required this.end,
    required this.total,
    required this.coveredDays,
    required this.estimatedDays,
  });

  int get periodDays => dayCount(start, end);

  /// Moyenne journalière sur les jours couverts.
  Consumption? get dailyAverage => coveredDays > 0 ? total / coveredDays : null;
}

/// Nombre de jours calendaires entre deux minuits (robuste aux changements
/// d'heure).
int dayCount(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day)
        .difference(DateTime.utc(a.year, a.month, a.day))
        .inDays;

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
DateTime startOfWeek(DateTime d) => addDays(startOfDay(d), -(d.weekday - 1));
DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month);

/// Calcule les consommations à partir des index cumulés.
///
/// Principe : entre deux relevés, on suppose une consommation régulière
/// (interpolation linéaire des index). Un jour sans relevé reçoit donc la
/// moyenne de la période qui l'entoure, et le total reste toujours exact
/// entre deux relevés réels.
class ConsumptionStats {
  final List<Reading> readings; // triés par date croissante

  ConsumptionStats(Iterable<Reading> readings)
      : readings = (readings.toList()..sort((a, b) => a.at.compareTo(b.at)));

  bool get hasData => readings.length >= 2;
  DateTime? get firstAt => readings.isEmpty ? null : readings.first.at;
  DateTime? get lastAt => readings.isEmpty ? null : readings.last.at;

  /// Index interpolés à l'instant [t] (null hors de la plage des relevés).
  Consumption? indexAt(DateTime t) {
    if (readings.isEmpty) return null;
    if (t.isBefore(readings.first.at) || t.isAfter(readings.last.at)) {
      return null;
    }
    for (var i = 0; i < readings.length - 1; i++) {
      final a = readings[i], b = readings[i + 1];
      if (!t.isAfter(b.at)) {
        final span = b.at.difference(a.at).inMilliseconds;
        if (span == 0) return Consumption(b.hc, b.hp);
        final f = t.difference(a.at).inMilliseconds / span;
        return Consumption(
          a.hc + (b.hc - a.hc) * f,
          a.hp + (b.hp - a.hp) * f,
        );
      }
    }
    final last = readings.last;
    return Consumption(last.hc, last.hp);
  }

  /// Consommation entre deux instants (bornés à la plage des relevés).
  /// Les baisses d'index (compteur changé, faute de frappe) comptent pour 0.
  Consumption between(DateTime from, DateTime to) {
    if (!hasData) return Consumption.zero;
    final a = _clamp(from), b = _clamp(to);
    if (!b.isAfter(a)) return Consumption.zero;
    // Somme segment par segment pour pouvoir ignorer les baisses d'index.
    var hc = 0.0, hp = 0.0;
    for (var i = 0; i < readings.length - 1; i++) {
      final s = readings[i].at, e = readings[i + 1].at;
      final lo = s.isAfter(a) ? s : a;
      final hi = e.isBefore(b) ? e : b;
      if (!hi.isAfter(lo)) continue;
      final span = e.difference(s).inMilliseconds;
      if (span == 0) continue;
      final f = hi.difference(lo).inMilliseconds / span;
      final dhc = readings[i + 1].hc - readings[i].hc;
      final dhp = readings[i + 1].hp - readings[i].hp;
      if (dhc > 0) hc += dhc * f;
      if (dhp > 0) hp += dhp * f;
    }
    return Consumption(hc, hp);
  }

  DateTime _clamp(DateTime t) {
    if (t.isBefore(readings.first.at)) return readings.first.at;
    if (t.isAfter(readings.last.at)) return readings.last.at;
    return t;
  }

  bool _hasReadingIn(DateTime from, DateTime to) =>
      readings.any((r) => !r.at.isBefore(from) && r.at.isBefore(to));

  /// Consommation de chaque journée entièrement couverte par les relevés.
  /// Les journées partielles (avant le 1er relevé / après le dernier) sont
  /// exclues pour ne pas fausser les moyennes.
  List<DailyConsumption> daily() {
    if (!hasData) return const [];
    final result = <DailyConsumption>[];
    var day = addDays(startOfDay(readings.first.at), 0);
    if (day.isBefore(readings.first.at)) day = addDays(day, 1);
    while (true) {
      final next = addDays(day, 1);
      if (next.isAfter(readings.last.at)) break;
      result.add(DailyConsumption(
        day,
        between(day, next),
        estimated: !_hasReadingIn(day, next),
      ));
      day = next;
    }
    return result;
  }

  /// Regroupe les journées par période (semaine ou mois).
  List<PeriodConsumption> grouped(DateTime Function(DateTime) periodStart,
      DateTime Function(DateTime) nextPeriodStart) {
    final days = daily();
    final out = <PeriodConsumption>[];
    DateTime? cur;
    var total = Consumption.zero;
    var covered = 0, estimated = 0;
    void flush() {
      if (cur == null) return;
      out.add(PeriodConsumption(
        start: cur,
        end: nextPeriodStart(cur),
        total: total,
        coveredDays: covered,
        estimatedDays: estimated,
      ));
    }

    for (final d in days) {
      final ps = periodStart(d.day);
      if (cur == null || ps != cur) {
        flush();
        cur = ps;
        total = Consumption.zero;
        covered = 0;
        estimated = 0;
      }
      total = total + d.value;
      covered++;
      if (d.estimated) estimated++;
    }
    flush();
    return out;
  }

  List<PeriodConsumption> weekly() =>
      grouped(startOfWeek, (s) => addDays(s, 7));

  List<PeriodConsumption> monthly() =>
      grouped(startOfMonth, (s) => DateTime(s.year, s.month + 1));

  /// Moyenne journalière sur les [days] jours précédant le dernier relevé
  /// (ou depuis le premier relevé si [days] est null). Basée sur le temps
  /// réel écoulé, donc juste même si des jours n'ont pas été relevés.
  Consumption? averagePerDay({int? days}) {
    if (!hasData) return null;
    final end = readings.last.at;
    var start = readings.first.at;
    if (days != null) {
      final s = end.subtract(Duration(days: days));
      if (s.isAfter(start)) start = s;
    }
    if (!end.isAfter(start)) return null;
    final span = end.difference(start).inMinutes / (24 * 60);
    if (span < 0.5) return null; // trop court pour être significatif
    return between(start, end) / span;
  }

  /// Moyenne journalière entre [from] et [to], bornée à la plage des
  /// relevés. null si la partie couverte fait moins d'une demi-journée.
  Consumption? averageBetween(DateTime from, DateTime to) {
    if (!hasData) return null;
    final a = _clamp(from), b = _clamp(to);
    final span = b.difference(a).inMinutes / (24 * 60);
    if (span < 0.5) return null;
    return between(a, b) / span;
  }

  /// Semaine en cours (du lundi jusqu'au dernier relevé).
  PeriodSoFar? currentWeek([DateTime? now]) =>
      _soFar(startOfWeek(now ?? DateTime.now()), 7);

  /// Mois en cours (du 1er jusqu'au dernier relevé).
  PeriodSoFar? currentMonth([DateTime? now]) {
    final s = startOfMonth(now ?? DateTime.now());
    return _soFar(s, dayCount(s, DateTime(s.year, s.month + 1)));
  }

  PeriodSoFar? _soFar(DateTime start, int periodDays) {
    if (!hasData || readings.last.at.isBefore(start)) return null;
    final from = readings.first.at.isAfter(start) ? readings.first.at : start;
    final days = readings.last.at.difference(from).inMinutes / (24 * 60);
    if (days <= 0) return null;
    final total = between(from, readings.last.at);
    return PeriodSoFar(start, total, days, periodDays);
  }

  /// Compare la moyenne journalière de [current] à celle de la période
  /// [prevStart, prevEnd). Renvoie la variation relative (0.1 = +10 %).
  double? changeVs(Consumption? current, DateTime prevStart, DateTime prevEnd) {
    final prev = averageBetween(prevStart, prevEnd);
    if (current == null || prev == null || prev.total <= 0) return null;
    // Ne compare que si la période précédente est assez couverte (≥ 50 %).
    final a = _clamp(prevStart), b = _clamp(prevEnd);
    final covered = b.difference(a).inMinutes / prevEnd.difference(prevStart).inMinutes;
    if (covered < 0.5) return null;
    return current.total / prev.total - 1;
  }

  /// Fraction (0..1) de l'intervalle [from, to) couverte par les relevés.
  double coverage(DateTime from, DateTime to) {
    if (!hasData) return 0;
    final a = _clamp(from), b = _clamp(to);
    final total = to.difference(from).inMinutes;
    if (total <= 0 || !b.isAfter(a)) return 0;
    return b.difference(a).inMinutes / total;
  }

  /// Une barre par jour à partir de [start] sur [count] jours. Un jour
  /// partiellement couvert (premier jour, jour en cours) est inclus et
  /// marqué [DayBar.partial].
  List<DayBar> dayBars(DateTime start, int count) => [
        for (var i = 0; i < count; i++) _dayBar(addDays(start, i)),
      ];

  DayBar _dayBar(DateTime day) {
    final next = addDays(day, 1);
    final cov = coverage(day, next);
    if (cov <= 0) return DayBar(day, null);
    return DayBar(
      day,
      between(day, next),
      partial: cov < 0.999,
      estimated: !_hasReadingIn(day, next),
    );
  }

  /// Semaines (lundis) couvertes par des relevés, de la plus ancienne à la
  /// plus récente.
  List<DateTime> weeksWithData() {
    if (!hasData) return const [];
    final out = <DateTime>[];
    var w = startOfWeek(readings.first.at);
    final lastWeek = startOfWeek(readings.last.at);
    while (!w.isAfter(lastWeek)) {
      out.add(w);
      w = addDays(w, 7);
    }
    return out;
  }

  /// Mois couverts par des relevés, du plus ancien au plus récent.
  List<DateTime> monthsWithData() {
    if (!hasData) return const [];
    final out = <DateTime>[];
    var m = startOfMonth(readings.first.at);
    final last = startOfMonth(readings.last.at);
    while (!m.isAfter(last)) {
      out.add(m);
      m = DateTime(m.year, m.month + 1);
    }
    return out;
  }

  /// Comparaison « au même moment » : consommation de [start] jusqu'au
  /// dernier relevé, contre la même durée à partir de [prevStart].
  SamePointComparison? samePoint(DateTime start, DateTime prevStart) {
    if (!hasData || !readings.last.at.isAfter(start)) return null;
    final elapsed = readings.last.at.difference(start);
    final prevEnd = prevStart.add(elapsed);
    if (coverage(prevStart, prevEnd) < 0.95) return null;
    return SamePointComparison(
      between(start, readings.last.at),
      between(prevStart, prevEnd),
      readings.last.at,
    );
  }
}

/// Consommation d'un jour pour les graphiques en barres.
class DayBar {
  final DateTime day;
  final Consumption? value; // null = aucune donnée ce jour-là
  final bool partial; // jour couvert en partie seulement (ex. aujourd'hui)
  final bool estimated; // aucun relevé ce jour-là (valeur lissée)
  const DayBar(this.day, this.value, {this.partial = false, this.estimated = false});
}

/// Résultat de [ConsumptionStats.samePoint].
class SamePointComparison {
  final Consumption current;
  final Consumption previous;
  final DateTime at;
  const SamePointComparison(this.current, this.previous, this.at);
  double? get change => previous.total > 0 ? current.total / previous.total - 1 : null;
}

/// Période en cours : consommé jusqu'au dernier relevé.
class PeriodSoFar {
  final DateTime start;
  final Consumption total;
  final double elapsedDays;
  final int periodDays;
  const PeriodSoFar(this.start, this.total, this.elapsedDays, this.periodDays);

  Consumption get dailyAverage => total / elapsedDays;
  Consumption get projected => dailyAverage * periodDays;
}
