import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../format.dart';
import '../stats/consumption_stats.dart';
import '../widgets/consumption_tile.dart';

enum _Mode { day, week, month }

const targetColor = Color(0xFFD32F2F);
const noteColor = Color(0xFF8E24AA);

class _Bar {
  final String label;
  final String detailTitle;
  final Consumption value; // valeur affichée (kWh ou kWh/j)
  final Consumption? total; // total de la période (semaine/mois)
  final String? info;
  final bool estimated;
  final List<String> notes;
  final double? change; // variation vs période précédente (moyenne / jour)
  _Bar(this.label, this.detailTitle, this.value,
      {this.total, this.info, this.estimated = false, this.notes = const [], this.change});
}

class ChartsScreen extends StatefulWidget {
  final AppState state;
  const ChartsScreen({super.key, required this.state});

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  _Mode _mode = _Mode.day;

  List<String> _notes(DateTime from, DateTime to) => [
        for (final r in widget.state.readings)
          if (r.note != null && !r.at.isBefore(from) && r.at.isBefore(to)) r.note!,
      ];

  List<_Bar> _periodBars(List<PeriodConsumption> periods, String Function(PeriodConsumption) label,
      String Function(PeriodConsumption) title) {
    final out = <_Bar>[];
    for (var i = math.max(0, periods.length - 12); i < periods.length; i++) {
      final p = periods[i];
      final prev = i > 0 ? periods[i - 1].dailyAverage : null;
      final cur = p.dailyAverage;
      out.add(_Bar(
        label(p),
        title(p),
        cur ?? Consumption.zero,
        total: p.total,
        estimated: p.estimatedDays * 2 > p.coveredDays,
        info: _coverage(p),
        notes: _notes(p.start, p.end),
        change: (cur != null && prev != null && prev.total > 0) ? cur.total / prev.total - 1 : null,
      ));
    }
    return out;
  }

  List<_Bar> _bars() {
    final stats = widget.state.stats;
    switch (_mode) {
      case _Mode.day:
        final days = stats.daily();
        return days.skip(math.max(0, days.length - 31)).map((d) => _Bar(
              fmtDayShort(d.day),
              fmtDate(d.day),
              d.value,
              estimated: d.estimated,
              info: d.estimated ? 'estimé (pas de relevé ce jour-là)' : null,
              notes: _notes(d.day, addDays(d.day, 1)),
            )).toList();
      case _Mode.week:
        return _periodBars(stats.weekly(), (w) => fmtDayShort(w.start), (w) => 'Semaine du ${fmtDate(w.start)}');
      case _Mode.month:
        return _periodBars(stats.monthly(), (m) => fmtMonthShort(m.start), (m) => fmtMonth(m.start));
    }
  }

  String _coverage(PeriodConsumption p) {
    final parts = ['${p.coveredDays}/${p.periodDays} j couverts'];
    if (p.estimatedDays > 0) parts.add('${p.estimatedDays} j estimés');
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final bars = _bars();
    final settings = widget.state.settings;
    final perDay = _mode != _Mode.day;
    final target = settings.targetPerDay;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: [
        SegmentedButton<_Mode>(
          segments: const [
            ButtonSegment(value: _Mode.day, label: Text('Jours')),
            ButtonSegment(value: _Mode.week, label: Text('Semaines')),
            ButtonSegment(value: _Mode.month, label: Text('Mois')),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() => _mode = s.first),
        ),
        const SizedBox(height: 12),
        if (bars.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Il faut des relevés couvrant au moins une journée complète '
              '(par exemple un relevé hier soir et un ce soir).',
              textAlign: TextAlign.center,
            ),
          )
        else ...[
          Text(perDay ? 'Moyenne par jour (kWh)' : 'Consommation par jour (kWh)',
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SizedBox(height: 240, child: _chart(context, bars, perDay ? target : null)),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.center, spacing: 16, runSpacing: 4, children: [
            _legend(hcColor, 'Heures creuses'),
            _legend(hpColor, 'Heures pleines'),
            _legend(_faded(context, hcColor), 'Estimé'),
            if (bars.any((b) => b.notes.isNotEmpty))
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.sticky_note_2, size: 12, color: noteColor),
                const SizedBox(width: 4),
                const Text('Note', style: TextStyle(fontSize: 12)),
              ]),
            if (perDay && target != null)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 14, height: 2, color: targetColor),
                const SizedBox(width: 4),
                Text('Objectif ${fmtKwh(target)} / j', style: const TextStyle(fontSize: 12)),
              ]),
          ]),
          const SizedBox(height: 12),
          for (final b in bars.reversed)
            Card(
              child: ListTile(
                title: Text(b.detailTitle),
                subtitle: Text([
                  'HC ${fmtKwh(b.value.hc)} · HP ${fmtKwh(b.value.hp)}${perDay ? ' (par jour)' : ''}',
                  if (b.total != null) 'Total : ${fmtKwh(b.total!.total)}',
                  if (settings.hasPrices)
                    'Coût : ${fmtEur((b.total ?? b.value).hc * settings.priceHc! + (b.total ?? b.value).hp * settings.priceHp!)}',
                  ?b.info,
                  for (final n in b.notes) '📝 $n',
                ].join('\n')),
                trailing: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${fmtKwh(b.value.total)}${perDay ? ' / j' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (b.change != null) ...[
                      const SizedBox(height: 4),
                      ChangeChip(change: b.change!),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, color: c),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ]);

  /// Couleur atténuée (opaque) pour les jours estimés.
  Color _faded(BuildContext context, Color c) =>
      Color.lerp(c, Theme.of(context).colorScheme.surface, 0.55)!;

  Widget _chart(BuildContext context, List<_Bar> bars, double? target) {
    final maxY = math.max(bars.map((b) => b.value.total).fold<double>(0, math.max), target ?? 0);
    final width = bars.length > 20 ? 6.0 : 14.0;
    final labelEvery = (bars.length / 6).ceil().clamp(1, 100);
    return BarChart(
      BarChartData(
        maxY: maxY <= 0 ? 1 : maxY * 1.15,
        gridData: const FlGridData(drawVerticalLine: false),
        extraLinesData: ExtraLinesData(horizontalLines: [
          if (target != null)
            HorizontalLine(y: target, color: targetColor, strokeWidth: 2, dashArray: [6, 4]),
        ]),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) {
              final b = bars[group.x];
              return BarTooltipItem(
                [b.detailTitle, fmtKwh(b.value.total), ...b.notes.map((n) => '📝 $n')].join('\n'),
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
              reservedSize: 32,
              getTitlesWidget: (v, meta) {
                // Pas d'étiquette sur le maximum (valeur non ronde).
                if (v == meta.max && v % meta.appliedInterval != 0) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  child: Text(meta.formattedValue, style: const TextStyle(fontSize: 11)),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= bars.length) return const SizedBox.shrink();
                final showLabel = (bars.length - 1 - i) % labelEvery == 0;
                final hasNote = bars[i].notes.isNotEmpty;
                if (!showLabel && !hasNote) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  space: 2,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (hasNote) Icon(Icons.sticky_note_2, size: 12, color: noteColor),
                    if (showLabel) Text(bars[i].label, style: const TextStyle(fontSize: 10)),
                  ]),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < bars.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: bars[i].value.total,
                width: width,
                color: Colors.transparent,
                borderRadius: BorderRadius.zero,
                rodStackItems: [
                  BarChartRodStackItem(0, bars[i].value.hc,
                      bars[i].estimated ? _faded(context, hcColor) : hcColor),
                  BarChartRodStackItem(bars[i].value.hc, bars[i].value.total,
                      bars[i].estimated ? _faded(context, hpColor) : hpColor),
                ],
              ),
            ]),
        ],
      ),
    );
  }
}
