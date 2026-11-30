import 'package:flutter_test/flutter_test.dart';
import 'package:linky_suivi/data/csv_codec.dart';
import 'package:linky_suivi/data/reading.dart';
import 'package:linky_suivi/stats/consumption_stats.dart';
import 'package:linky_suivi/services/home_widget_service.dart';

Reading r(int day, int hour, double hc, double hp) =>
    Reading(at: DateTime(2026, 11, day, hour), hc: hc, hp: hp);

void main() {
  test('relevés quotidiens à 20h : conso par jour interpolée', () {
    // 10 kWh/j réguliers : 4 HC + 6 HP.
    final s = ConsumptionStats([
      r(1, 20, 1000, 2000),
      r(2, 20, 1004, 2006),
      r(3, 20, 1008, 2012),
    ]);
    final d = s.daily();
    expect(d.length, 1); // seule la journée du 2 est entièrement couverte
    expect(d.single.day, DateTime(2026, 11, 2));
    expect(d.single.value.hc, closeTo(4, 1e-9));
    expect(d.single.value.hp, closeTo(6, 1e-9));
    expect(d.single.estimated, isFalse);
  });

  test('jours manquants : total exact, répartition moyenne, marqués estimés', () {
    final s = ConsumptionStats([
      r(1, 0, 0, 0),
      r(2, 0, 3, 7), // 10 kWh le 1er
      r(6, 0, 23, 27), // 40 kWh sur 4 jours sans relevé
    ]);
    final d = s.daily();
    expect(d.length, 5);
    expect(d[0].value.total, closeTo(10, 1e-9));
    expect(d[0].estimated, isFalse);
    for (final day in d.skip(1)) {
      expect(day.value.total, closeTo(10, 1e-9));
      expect(day.value.hc, closeTo(5, 1e-9));
    }
    // Relevés le 1, le 2 et le 6 (à minuit) : les jours 3, 4 et 5 sont oubliés.
    expect(d.map((e) => e.estimated).toList(), [false, false, true, true, true]);
    final sum = d.fold<double>(0, (a, b) => a + b.value.total);
    expect(sum, closeTo(50, 1e-9));
  });

  test('moyenne par jour basée sur le temps écoulé', () {
    final s = ConsumptionStats([
      r(1, 8, 0, 0),
      r(11, 8, 50, 100), // 150 kWh en 10 jours
    ]);
    final avg = s.averagePerDay()!;
    expect(avg.total, closeTo(15, 1e-9));
    expect(avg.hcShare, closeTo(1 / 3, 1e-9));
    final last7 = s.averagePerDay(days: 7)!;
    expect(last7.total, closeTo(15, 1e-9));
  });

  test('ordre de saisie quelconque et baisse d\'index ignorée', () {
    final s = ConsumptionStats([
      r(3, 0, 20, 20),
      r(1, 0, 0, 0),
      r(2, 0, 10, 10),
      r(4, 0, 5, 30), // HC qui baisse (compteur changé / faute)
    ]);
    final d = s.daily();
    expect(d.map((e) => e.value.total).toList(), [20, 20, 10]);
  });

  test('regroupement par semaine et par mois', () {
    final readings = <Reading>[];
    for (var i = 0; i <= 40; i++) {
      final at = DateTime(2026, 10, 20 + i, 0);
      readings.add(Reading(at: at, hc: i * 4.0, hp: i * 6.0));
    }
    final s = ConsumptionStats(readings);
    final months = s.monthly();
    expect(months.first.start, DateTime(2026, 10));
    expect(months.first.coveredDays, 12); // 20 → 31 octobre
    expect(months.first.dailyAverage!.total, closeTo(10, 1e-9));
    final weeks = s.weekly();
    expect(weeks.every((w) => w.start.weekday == DateTime.monday), isTrue);
    expect(weeks[1].coveredDays, 7);
    expect(weeks[1].total.total, closeTo(70, 1e-9));
  });

  test('pas de stats avec un seul relevé', () {
    final s = ConsumptionStats([r(1, 0, 0, 0)]);
    expect(s.hasData, isFalse);
    expect(s.daily(), isEmpty);
    expect(s.averagePerDay(), isNull);
  });

  test('CSV aller-retour', () {
    final list = [
      Reading(at: DateTime(2026, 11, 1, 20, 5), hc: 1234.5, hp: 6789, note: 'test; ok'),
      Reading(at: DateTime(2026, 11, 2, 20), hc: 1240, hp: 6795),
    ];
    final back = CsvCodec.decode(CsvCodec.encode(list));
    expect(back.length, 2);
    expect(back[0].at, list[0].at);
    expect(back[0].hc, 1234.5);
    expect(back[0].note, 'test  ok');
    expect(back[1].note, isNull);
    expect(CsvCodec.decode('2026-11-03T08:00;12,5;30').single.hc, 12.5);
  });

  test('semaine en cours et comparaison avec la semaine précédente', () {
    // 10 kWh/j la semaine du 16/11, puis 12 kWh/j à partir du 23/11 (lundi).
    final readings = <Reading>[];
    var hc = 0.0;
    for (var d = 16; d <= 26; d++) {
      readings.add(Reading(at: DateTime(2026, 11, d), hc: hc, hp: 0));
      hc += d < 23 ? 10 : 12;
    }
    final s = ConsumptionStats(readings);
    final now = DateTime(2026, 11, 26, 12);
    final w = s.currentWeek(now)!;
    expect(w.start, DateTime(2026, 11, 23));
    expect(w.elapsedDays, closeTo(3, 1e-9));
    expect(w.total.total, closeTo(36, 1e-9));
    expect(w.dailyAverage.total, closeTo(12, 1e-9));
    final c = s.changeVs(w.dailyAverage, DateTime(2026, 11, 16), DateTime(2026, 11, 23));
    expect(c, closeTo(0.2, 1e-9));
    // Période précédente non couverte → pas de comparaison.
    expect(s.changeVs(w.dailyAverage, DateTime(2026, 11, 9), DateTime(2026, 11, 16)), isNull);
  });

  test('barres par jour : jour en cours partiel et données du widget', () {
    final s = ConsumptionStats([
      r(23, 0, 0, 0), // lundi 23/11 minuit
      r(24, 0, 4, 6),
      r(25, 12, 10, 15), // mercredi midi
    ]);
    final bars = s.dayBars(DateTime(2026, 11, 23), 7);
    expect(bars[0].value!.total, closeTo(10, 1e-9));
    expect(bars[0].partial, isFalse);
    expect(bars[2].partial, isTrue); // mercredi couvert jusqu'à midi
    expect(bars[2].value!.total, closeTo(5, 1e-9));
    expect(bars[3].value, isNull);
    expect(s.weeksWithData(), [DateTime(2026, 11, 23)]);
    final w = HomeWidgetService.buildWeeks(s, target: 12).single;
    expect(w['start'], '2026-11-23');
    expect(w['flag'], [1, 1, 2, 0, 0, 0, 0]);
    expect(w['title'], 'Semaine du 23 au 29 nov.');
  });
}
