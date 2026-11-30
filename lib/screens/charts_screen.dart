import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../format.dart';
import '../stats/consumption_stats.dart';
import '../widgets/consumption_tile.dart';

enum _Mode { day, week, month }

class _Bar {
  final String label;
  final String detailTitle;
  final Consumption value; // valeur affichée (kWh ou kWh/j)
  final Consumption? total; // total de la période (semaine/mois)
  final String? info;
  final bool estimated;
  _Bar(this.label, this.detailTitle, this.value,
      {this.total, this.info, this.estimated = false});
}

class ChartsScreen extends StatefulWidget {
  final AppState state;
  const ChartsScreen({super.key, required this.state});

  @override
  State<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends State<ChartsScreen> {
  _Mode _mode = _Mode.day;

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
            )).toList();
      case _Mode.week:
        final weeks = stats.weekly();
        return weeks.skip(math.max(0, weeks.length - 12)).map((w) => _Bar(
              fmtDayShort(w.start),
              'Semaine du ${fmtDate(w.start)}',
              w.dailyAverage ?? Consumption.zero,
              total: w.total,
              estimated: w.estimatedDays * 2 > w.coveredDays,
              info: _coverage(w),
            )).toList();
      case _Mode.month:
        final months = stats.monthly();
        return months.skip(math.max(0, months.length - 12)).map((m) => _Bar(
              fmtMonthShort(m.start),
              fmtMonth(m.start),
              m.dailyAverage ?? Consumption.zero,
              total: m.total,
              estimated: m.estimatedDays * 2 > m.coveredDays,
              info: _coverage(m),
            )).toList();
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
          SizedBox(height: 240, child: _chart(context, bars)),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _legend(hcColor, 'Heures creuses'),
            const SizedBox(width: 16),
            _legend(hpColor, 'Heures pleines'),
            const SizedBox(width: 16),
            _legend(_faded(context, hcColor), 'Estimé'),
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
                ].join('\n')),
                trailing: Text(
                  '${fmtKwh(b.value.total)}${perDay ? '\n/ jour' : ''}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.bold),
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

  Widget _chart(BuildContext context, List<_Bar> bars) {
    final maxY = bars.map((b) => b.value.total).fold<double>(0, math.max);
    final width = bars.length > 20 ? 6.0 : 14.0;
    final labelEvery = (bars.length / 6).ceil().clamp(1, 100);
    return BarChart(
      BarChartData(
        maxY: maxY <= 0 ? 1 : maxY * 1.15,
        gridData: const FlGridData(drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) {
              final b = bars[group.x];
              return BarTooltipItem(
                '${b.detailTitle}\n${fmtKwh(b.value.total)}',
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
              reservedSize: 24,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= bars.length) return const SizedBox.shrink();
                if ((bars.length - 1 - i) % labelEvery != 0) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(bars[i].label, style: const TextStyle(fontSize: 10)),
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
