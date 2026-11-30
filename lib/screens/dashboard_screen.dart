import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../format.dart';
import '../stats/consumption_stats.dart';
import '../theme.dart';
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
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset('assets/icon.png', width: 96, height: 96),
            ),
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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        _Hero(state: state, onNewReading: onNewReading),
        const SizedBox(height: 6),
        if (!stats.hasData)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Encore un relevé (demain par exemple) et les statistiques apparaissent.'),
          )
        else ...[
          if (yesterday != null)
            ConsumptionCard(
              icon: Icons.today_outlined,
              title: 'Dernière journée complète',
              subtitle: '${fmtDate(yesterday.day)}${yesterday.estimated ? ' · estimée (pas de relevé ce jour-là)' : ''}',
              value: yesterday.value,
              settings: settings,
            ),
          _ComparisonCard(state: state),
          ConsumptionCard(
            icon: Icons.date_range_outlined,
            title: 'Moyenne par jour · 7 derniers jours',
            value: stats.averagePerDay(days: 7),
            settings: settings,
            unitSuffix: ' / j',
          ),
          ConsumptionCard(
            icon: Icons.calendar_month_outlined,
            title: 'Moyenne par jour · 30 derniers jours',
            value: stats.averagePerDay(days: 30),
            settings: settings,
            unitSuffix: ' / j',
          ),
          ConsumptionCard(
            icon: Icons.all_inclusive,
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

/// En-tête coloré : semaine en cours + état du relevé du jour.
class _Hero extends StatelessWidget {
  final AppState state;
  final VoidCallback onNewReading;
  const _Hero({required this.state, required this.onNewReading});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final stats = state.stats;
    final week = stats.currentWeek(now);
    final ws = startOfWeek(now);
    final change = week == null ? null : stats.changeVs(week.dailyAverage, addDays(ws, -7), ws);
    final last = state.last!;
    const white = Colors.white;
    final dim = Colors.white.withValues(alpha: 0.75);
    return Container(
      decoration: BoxDecoration(
        gradient: Brand.heroGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(color: Brand.violet.withValues(alpha: 0.30), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.bolt, color: Brand.bolt, size: 22),
            const SizedBox(width: 6),
            Expanded(
              child: Text('Semaine du ${fmtDayShort(ws)}',
                  style: TextStyle(color: dim, fontWeight: FontWeight.w600)),
            ),
            if (change != null) _HeroChange(change: change),
          ]),
          const SizedBox(height: 10),
          Text(
            week == null ? '—' : fmtKwh(week.total.total),
            style: const TextStyle(color: white, fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1),
          ),
          Text(
            week == null
                ? 'Pas encore de relevé cette semaine'
                : '${fmtKwh(week.dailyAverage.total)} / jour en moyenne'
                    '${week.total.hcShare != null ? ' · ${fmtPct(week.total.hcShare!)} en HC' : ''}',
            style: TextStyle(color: dim),
          ),
          if (week != null && week.total.total > 0) ...[
            const SizedBox(height: 12),
            HcHpBar(value: week.total),
          ],
          const SizedBox(height: 16),
          Row(children: [
            Icon(state.readingDoneToday ? Icons.check_circle : Icons.schedule, color: white, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                state.readingDoneToday
                    ? 'Relevé du jour fait · ${fmtAgo(last.at)}'
                    : 'Dernier relevé ${fmtAgo(last.at)}',
                style: const TextStyle(color: white, fontWeight: FontWeight.w600),
              ),
            ),
            if (!state.readingDoneToday)
              FilledButton.icon(
                onPressed: onNewReading,
                style: FilledButton.styleFrom(
                  backgroundColor: Brand.bolt,
                  foregroundColor: Brand.boltDark,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Relever'),
              ),
          ]),
        ],
      ),
    );
  }
}

class _HeroChange extends StatelessWidget {
  final double change;
  const _HeroChange({required this.change});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(change > 0 ? Icons.trending_up : Icons.trending_down, size: 16, color: Colors.white),
          const SizedBox(width: 4),
          Text('${fmtChange(change)} vs sem. dern.',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
        ]),
      );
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
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.compare_arrows, size: 18, color: Theme.of(context).colorScheme.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Comparaison (moyenne par jour)',
                    style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ]),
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
      icon: Icons.insights_outlined,
      title: 'Projection ${fmtMonth(m.start)}',
      subtitle: 'Basée sur ${fmtDays(m.elapsedDays)} sur ${m.periodDays}',
      value: m.projected,
      settings: state.settings,
    );
  }
}
