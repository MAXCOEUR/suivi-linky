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

/// Mois en cours : consommé jusqu'ici + projection sur le mois entier.
class _MonthProjection extends StatelessWidget {
  final AppState state;
  const _MonthProjection({required this.state});

  @override
  Widget build(BuildContext context) {
    final months = state.stats.monthly();
    if (months.isEmpty) return const SizedBox.shrink();
    final m = months.last;
    final avg = m.dailyAverage;
    if (avg == null) return const SizedBox.shrink();
    final projected = avg * m.periodDays;
    return ConsumptionCard(
      title: 'Projection ${fmtMonth(m.start)}',
      subtitle: 'Basée sur ${m.coveredDays} jour(s) sur ${m.periodDays}',
      value: projected,
      settings: state.settings,
    );
  }
}
