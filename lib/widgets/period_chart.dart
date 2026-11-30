import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../format.dart';
import '../stats/consumption_stats.dart';
import 'consumption_tile.dart';

const targetColor = Color(0xFFD32F2F);
const noteColor = Color(0xFF8E24AA);

enum PeriodKind { week, month }

/// Couleur atténuée (opaque) pour les jours estimés ou incomplets.
Color fadedColor(BuildContext context, Color c) =>
    Color.lerp(c, Theme.of(context).colorScheme.surface, 0.55)!;

/// Une période (semaine ou mois) découpée en jours, et sa période précédente.
class PeriodData {
  final PeriodKind kind;
  final DateTime start;
  final DateTime end; // exclusif
  final List<DayBar> bars;
  final List<DayBar> previousBars;
  final DateTime previousStart;
  final DateTime previousEnd;

  PeriodData._(this.kind, this.start, this.end, this.bars, this.previousBars,
      this.previousStart, this.previousEnd);

  factory PeriodData.of(ConsumptionStats stats, PeriodKind kind, DateTime start) {
    late DateTime end, prevStart;
    if (kind == PeriodKind.week) {
      end = addDays(start, 7);
      prevStart = addDays(start, -7);
    } else {
      end = DateTime(start.year, start.month + 1);
      prevStart = DateTime(start.year, start.month - 1);
    }
    final n = dayCount(start, end);
    final prevN = dayCount(prevStart, start);
    return PeriodData._(kind, start, end, stats.dayBars(start, n),
        stats.dayBars(prevStart, prevN), prevStart, start);
  }

  Consumption get total =>
      bars.fold(Consumption.zero, (a, b) => b.value == null ? a : a + b.value!);

  String get title => kind == PeriodKind.week
      ? weekRangeLabel(start)
      : toBeginningOfSentenceCase(fmtMonth(start));

  /// « la semaine d'avant » / « le mois d'avant »
  String get previousName => kind == PeriodKind.week ? 'la semaine d\'avant' : 'le mois d\'avant';

  /// « à la semaine d'avant » / « au mois d'avant »
  String get toPrevious => kind == PeriodKind.week ? 'à la semaine d\'avant' : 'au mois d\'avant';
}

/// « 23 – 29 nov. » ou « 28 oct. – 3 nov. »
String weekRangeLabel(DateTime monday) {
  final sunday = addDays(monday, 6);
  final m = DateFormat('MMM', 'fr_FR');
  if (monday.month == sunday.month) {
    return '${monday.day} – ${sunday.day} ${m.format(sunday)}';
  }
  return '${monday.day} ${m.format(monday)} – ${sunday.day} ${m.format(sunday)}';
}

const _weekLetters = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

/// Carte « graphique en barres d'une période » avec navigation et mode
/// comparatif (barres de la période précédente à côté).
class PeriodChartCard extends StatefulWidget {
  final AppState state;
  final PeriodKind kind;
  final bool showDayList;
  final void Function(DateTime day)? onDayTap;

  const PeriodChartCard({
    super.key,
    required this.state,
    required this.kind,
    this.showDayList = false,
    this.onDayTap,
  });

  @override
  State<PeriodChartCard> createState() => _PeriodChartCardState();
}

class _PeriodChartCardState extends State<PeriodChartCard> {
  /// Décalage depuis la période la plus récente (0 = en cours, 1 = d'avant…).
  int _offset = 0;
  bool _compare = false;

  List<DateTime> _periods() {
    final s = widget.state.stats;
    final list = widget.kind == PeriodKind.week ? s.weeksWithData() : s.monthsWithData();
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final stats = widget.state.stats;
    final periods = _periods();
    final t = Theme.of(context).textTheme;
    if (periods.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Le graphique apparaît dès le 2e relevé.', textAlign: TextAlign.center),
        ),
      );
    }
    final offset = _offset.clamp(0, periods.length - 1);
    final start = periods[periods.length - 1 - offset];
    final data = PeriodData.of(stats, widget.kind, start);
    final total = data.total;
    final covered = stats.coverage(data.start, data.end) * dayCount(data.start, data.end);
    final avg = covered >= 0.5 ? total / covered : null;

    // Variation : « au même moment » si la période est en cours, sinon
    // moyenne par jour contre celle de la période précédente.
    double? change;
    String? changeLabel;
    final isCurrent = stats.lastAt!.isBefore(data.end);
    if (isCurrent) {
      final sp = stats.samePoint(data.start, data.previousStart);
      change = sp?.change;
      if (sp != null) {
        changeLabel = 'À ce stade : ${fmtKwh(sp.current.total)} contre ${fmtKwh(sp.previous.total)} '
            '${data.previousName}';
      }
    } else if (avg != null) {
      change = stats.changeVs(avg, data.previousStart, data.previousEnd);
      if (change != null) changeLabel = 'Moyenne par jour comparée ${data.toPrevious}';
    }

    final target = widget.state.settings.targetPerDay;
    final notes = <DateTime, List<String>>{};
    for (final r in widget.state.readings) {
      if (r.note != null && !r.at.isBefore(data.start) && r.at.isBefore(data.end)) {
        notes.putIfAbsent(startOfDay(r.at), () => []).add(r.note!);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  IconButton(
                    tooltip: 'Précédente',
                    onPressed: offset < periods.length - 1 ? () => setState(() => _offset = offset + 1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Column(children: [
                      Text(data.title,
                          style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          textAlign: TextAlign.center),
                      Text(
                        offset == 0
                            ? (widget.kind == PeriodKind.week ? 'Cette semaine' : 'Ce mois-ci')
                            : (widget.kind == PeriodKind.week
                                ? (offset == 1 ? 'Semaine dernière' : 'Il y a $offset semaines')
                                : (offset == 1 ? 'Mois dernier' : 'Il y a $offset mois')),
                        style: t.bodySmall,
                      ),
                    ]),
                  ),
                  IconButton(
                    tooltip: 'Suivante',
                    onPressed: offset > 0 ? () => setState(() => _offset = offset - 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ]),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(fmtKwh(total.total),
                            style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                        Text(
                          [
                            if (avg != null) '${fmtKwh(avg.total)} / jour',
                            if (total.hcShare != null) '${fmtPct(total.hcShare!)} en HC',
                            if (widget.state.settings.hasPrices)
                              fmtEur(total.hc * widget.state.settings.priceHc! +
                                  total.hp * widget.state.settings.priceHp!),
                          ].join(' · '),
                          style: t.bodySmall,
                        ),
                      ]),
                    ),
                    if (change != null) ChangeChip(change: change),
                  ]),
                ),
                if (changeLabel != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                    child: Text(changeLabel, style: t.bodySmall),
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 200,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PeriodBarChart(
                      bars: data.bars,
                      previousBars: _compare ? data.previousBars : null,
                      target: target,
                      notes: notes,
                      labelFor: (i, b) => widget.kind == PeriodKind.week
                          ? '${_weekLetters[i]}\n${b.day.day}'
                          : ((b.day.day == 1 || b.day.day % 5 == 0) ? '${b.day.day}' : ''),
                      onTap: widget.onDayTap == null ? null : (i) => widget.onDayTap!(data.bars[i].day),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilterChip(
                        label: Text('Comparer ${data.toPrevious}'),
                        selected: _compare,
                        onSelected: (v) => setState(() => _compare = v),
                        visualDensity: VisualDensity.compact,
                      ),
                      _legend(hcColor, 'HC'),
                      _legend(hpColor, 'HP'),
                      if (_compare) _legend(Theme.of(context).colorScheme.outlineVariant, 'Avant'),
                      if (target != null)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 14, height: 2, color: targetColor),
                          const SizedBox(width: 4),
                          Text('Objectif', style: t.labelSmall),
                        ]),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.showDayList)
          for (final b in data.bars.reversed)
            if (b.value != null)
              Card(
                child: ListTile(
                  title: Text(toBeginningOfSentenceCase(fmtDate(b.day))),
                  subtitle: Text([
                    'HC ${fmtKwh(b.value!.hc)} · HP ${fmtKwh(b.value!.hp)}',
                    if (b.partial) 'journée incomplète (relevés en cours)',
                    if (!b.partial && b.estimated) 'estimé (pas de relevé ce jour-là)',
                    for (final n in notes[b.day] ?? const <String>[]) '📝 $n',
                  ].join('\n')),
                  trailing: Text(fmtKwh(b.value!.total),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
      ],
    );
  }

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ]);
}

/// Barres empilées HC/HP par jour, avec en option une barre grise
/// « période précédente » à côté de chaque jour.
class PeriodBarChart extends StatelessWidget {
  final List<DayBar> bars;
  final List<DayBar>? previousBars;
  final double? target;
  final Map<DateTime, List<String>> notes;
  final String Function(int index, DayBar bar) labelFor;
  final void Function(int index)? onTap;

  const PeriodBarChart({
    super.key,
    required this.bars,
    this.previousBars,
    this.target,
    this.notes = const {},
    required this.labelFor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final prev = previousBars;
    double v(DayBar? b) => b?.value?.total ?? 0;
    var maxY = bars.map(v).fold<double>(0, math.max);
    if (prev != null) maxY = math.max(maxY, prev.map(v).fold<double>(0, math.max));
    if (target != null) maxY = math.max(maxY, target!);
    final many = bars.length > 10;
    final width = many ? (prev != null ? 4.0 : 6.0) : (prev != null ? 12.0 : 22.0);

    return BarChart(
      BarChartData(
        maxY: maxY <= 0 ? 1 : maxY * 1.15,
        alignment: BarChartAlignment.spaceAround,
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: scheme.outlineVariant.withValues(alpha: 0.5), strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        extraLinesData: ExtraLinesData(horizontalLines: [
          if (target != null)
            HorizontalLine(y: target!, color: targetColor, strokeWidth: 2, dashArray: [6, 4]),
        ]),
        barTouchData: BarTouchData(
          touchCallback: onTap == null
              ? null
              : (event, resp) {
                  if (event is FlTapUpEvent && resp?.spot != null) onTap!(resp!.spot!.touchedBarGroupIndex);
                },
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, rodIndex) {
              final b = bars[group.x];
              final isPrev = prev != null && rodIndex == 0;
              if (isPrev) {
                final p = group.x < prev.length ? prev[group.x] : null;
                return BarTooltipItem('Avant : ${p?.value == null ? '—' : fmtKwh(p!.value!.total)}',
                    const TextStyle(color: Colors.white, fontSize: 12));
              }
              return BarTooltipItem(
                [
                  fmtDate(b.day),
                  b.value == null ? 'pas de données' : fmtKwh(b.value!.total),
                  if (b.partial) '(incomplet)',
                  ...?notes[b.day]?.map((n) => '📝 $n'),
                ].join('\n'),
                const TextStyle(color: Colors.white, fontSize: 12),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              getTitlesWidget: (value, meta) {
                if (value == meta.max && value % meta.appliedInterval != 0) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(meta.formattedValue, style: const TextStyle(fontSize: 10)),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: many ? 30 : 40,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= bars.length) return const SizedBox.shrink();
                final label = labelFor(i, bars[i]);
                final hasNote = notes[bars[i].day]?.isNotEmpty ?? false;
                return SideTitleWidget(
                  meta: meta,
                  space: 4,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (label.isNotEmpty)
                      Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, height: 1.2)),
                    if (hasNote) const Icon(Icons.sticky_note_2, size: 11, color: noteColor),
                  ]),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < bars.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 2,
              barRods: [
                if (prev != null)
                  BarChartRodData(
                    toY: i < prev.length ? v(prev[i]) : 0,
                    width: width,
                    color: scheme.outlineVariant,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                _rod(context, bars[i], width),
              ],
            ),
        ],
      ),
    );
  }

  BarChartRodData _rod(BuildContext context, DayBar b, double width) {
    final val = b.value;
    if (val == null) {
      return BarChartRodData(toY: 0, width: width, color: Colors.transparent);
    }
    final faded = b.partial || b.estimated;
    final hc = faded ? fadedColor(context, hcColor) : hcColor;
    final hp = faded ? fadedColor(context, hpColor) : hpColor;
    return BarChartRodData(
      toY: val.total,
      width: width,
      color: Colors.transparent,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      rodStackItems: [
        BarChartRodStackItem(0, val.hc, hc),
        BarChartRodStackItem(val.hc, val.total, hp),
      ],
    );
  }
}
