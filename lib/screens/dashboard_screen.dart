import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../format.dart';
import '../stats/consumption_stats.dart';
import '../widgets/consumption_tile.dart';

class DashboardScreen extends StatelessWidget {
  final AppState state;
  final VoidCallback onNewReading;
  const DashboardScreen({super.key, required this.state, required this.onNewReading});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final last = state.last;
    final stats = state.stats;
    final settings = state.settings;

    if (last == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.electric_meter_outlined, size: 64),
            const SizedBox(height: 16),
            Text('Aucun relevé pour l\'instant', style: t.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'Notez les index « heures creuses » et « heures pleines » affichés par '
              'votre Linky. Les statistiques apparaissent dès le 2e relevé.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onNewReading,
              icon: const Icon(Icons.add),
              label: const Text('Premier relevé'),
            ),
          ]),
        ),
      );
    }

    final daily = stats.daily();
    final yesterday = daily.isEmpty ? null : daily.last;
    final total = stats.hasData ? stats.between(stats.firstAt!, stats.lastAt!) : null;
    final spanDays = stats.hasData
        ? stats.lastAt!.difference(stats.firstAt!).inHours / 24
        : 0.0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: [
        Card(
          color: state.readingDoneToday ? null : Theme.of(context).colorScheme.secondaryContainer,
          child: ListTile(
            leading: Icon(state.readingDoneToday ? Icons.check_circle : Icons.schedule),
            title: Text('Dernier relevé ${fmtAgo(last.at)}'),
            subtitle: Text('${fmtDateTime(last.at)}\n'
                'HC ${fmtIndex(last.hc)} · HP ${fmtIndex(last.hp)}'),
            isThreeLine: true,
            trailing: state.readingDoneToday
                ? null
                : IconButton.filledTonal(onPressed: onNewReading, icon: const Icon(Icons.add)),
          ),
        ),
        if (!stats.hasData)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Encore un relevé (demain par exemple) et les statistiques apparaissent.'),
          )
        else ...[
          if (yesterday != null)
            ConsumptionCard(
              title: 'Dernière journée complète',
              subtitle: '${fmtDate(yesterday.day)}${yesterday.estimated ? ' · estimée (pas de relevé ce jour-là)' : ''}',
              value: yesterday.value,
              settings: settings,
            ),
          _WeekCard(state: state),
          _ComparisonCard(state: state),
          ConsumptionCard(
            title: 'Moyenne par jour · 7 derniers jours',
            value: stats.averagePerDay(days: 7),
            settings: settings,
            unitSuffix: ' / j',
          ),
          ConsumptionCard(
            title: 'Moyenne par jour · 30 derniers jours',
            value: stats.averagePerDay(days: 30),
            settings: settings,
            unitSuffix: ' / j',
          ),
          ConsumptionCard(
            title: 'Depuis le premier relevé',
            subtitle: '${spanDays.toStringAsFixed(1).replaceAll('.', ',')} jours · '
                '${state.readings.length} relevés · moyenne ${fmtKwh((stats.averagePerDay() ?? Consumption.zero).total)} / j',
            value: total,
            settings: settings,
          ),
          _MonthProjection(state: state),
        ],
      ],
    );
  }
}

/// Semaine en cours (lundi → dernier relevé).
class _WeekCard extends StatelessWidget {
  final AppState state;
  const _WeekCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final w = state.stats.currentWeek();
    if (w == null) {
      return ConsumptionCard(
        title: 'Semaine en cours',
        subtitle: 'Pas encore de relevé cette semaine',
        value: null,
        settings: state.settings,
      );
    }
    return ConsumptionCard(
      title: 'Semaine en cours',
      subtitle: 'Depuis lundi (${fmtDays(w.elapsedDays)}) · moyenne ${fmtKwh(w.dailyAverage.total)} / j',
      value: w.total,
      settings: state.settings,
    );
  }
}

/// Évolution de la moyenne journalière par rapport aux périodes précédentes.
class _ComparisonCard extends StatelessWidget {
  final AppState state;
  const _ComparisonCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final stats = state.stats;
    final now = DateTime.now();
    final rows = <(String, Consumption, double?)>[];
    final week = stats.currentWeek(now);
    if (week != null) {
      final ws = startOfWeek(now);
      rows.add(('Cette semaine / semaine dernière', week.dailyAverage,
          stats.changeVs(week.dailyAverage, addDays(ws, -7), ws)));
    }
    final month = stats.currentMonth(now);
    if (month != null) {
      final ms = startOfMonth(now);
      rows.add(('Ce mois / ${fmtMonth(DateTime(ms.year, ms.month - 1))}', month.dailyAverage,
          stats.changeVs(month.dailyAverage, DateTime(ms.year, ms.month - 1), ms)));
      final ly = DateTime(ms.year - 1, ms.month);
      final lyChange = stats.changeVs(month.dailyAverage, ly, DateTime(ly.year, ly.month + 1));
      if (lyChange != null) {
        rows.add(('Ce mois / ${fmtMonth(ly)}', month.dailyAverage, lyChange));
      }
    }
    final avg30 = stats.averagePerDay(days: 30);
    if (avg30 != null && stats.hasData) {
      final end = stats.lastAt!;
      final s = end.subtract(const Duration(days: 30));
      rows.add(('30 derniers jours / 30 jours d\'avant', avg30,
          stats.changeVs(avg30, s.subtract(const Duration(days: 30)), s)));
    }
    if (rows.every((r) => r.$3 == null)) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Comparaison (moyenne par jour)', style: t.titleSmall),
            const SizedBox(height: 8),
            for (final (label, cur, change) in rows)
              if (change != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: Text('$label\n${fmtKwh(cur.total)} / j', style: t.bodyMedium)),
                    ChangeChip(change: change),
                  ]),
                ),
          ],
        ),
      ),
    );
  }
}

/// Mois en cours : consommé jusqu'ici + projection sur le mois entier.
class _MonthProjection extends StatelessWidget {
  final AppState state;
  const _MonthProjection({required this.state});

  @override
  Widget build(BuildContext context) {
    final m = state.stats.currentMonth();
    if (m == null || m.elapsedDays < 1) return const SizedBox.shrink();
    return ConsumptionCard(
      title: 'Projection ${fmtMonth(m.start)}',
      subtitle: 'Basée sur ${fmtDays(m.elapsedDays)} sur ${m.periodDays}',
      value: m.projected,
      settings: state.settings,
    );
  }
}
