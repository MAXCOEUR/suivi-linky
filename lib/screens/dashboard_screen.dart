import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../format.dart';
import '../stats/consumption_stats.dart';
import '../theme.dart';
import '../widgets/period_chart.dart';

class DashboardScreen extends StatelessWidget {
  final AppState state;
  final VoidCallback onNewReading;
  const DashboardScreen({super.key, required this.state, required this.onNewReading});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final last = state.last;
    final stats = state.stats;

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


    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        _Hero(state: state, onNewReading: onNewReading),
        const SizedBox(height: 10),
        if (!stats.hasData)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Encore un relevé (demain par exemple) et les graphiques apparaissent.'),
          )
        else ...[
          PeriodChartCard(state: state, kind: PeriodKind.week),
          const SizedBox(height: 4),
          _KeyFigures(state: state),
          const SizedBox(height: 4),
          PeriodChartCard(state: state, kind: PeriodKind.month),
        ],
      ],
    );
  }
}

/// En-tête coloré : aujourd'hui, hier, état du relevé du jour.
class _Hero extends StatelessWidget {
  final AppState state;
  final VoidCallback onNewReading;
  const _Hero({required this.state, required this.onNewReading});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final stats = state.stats;
    final today = startOfDay(now);
    final days = stats.dayBars(addDays(today, -1), 2);
    final yesterday = days[0], todayBar = days[1];
    final last = state.last!;
    const white = Colors.white;
    final dim = Colors.white.withValues(alpha: 0.78);
    final avg7 = stats.averagePerDay(days: 7);
    return Container(
      decoration: BoxDecoration(
        gradient: Brand.heroGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(color: Brand.violet.withValues(alpha: 0.30), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: _heroFigure('Aujourd\'hui', todayBar, white, dim, partialHint: true)),
            Container(width: 1, height: 48, color: Colors.white24),
            const SizedBox(width: 16),
            Expanded(child: _heroFigure('Hier', yesterday, white, dim)),
          ]),
          if (avg7 != null) ...[
            const SizedBox(height: 8),
            Text('Moyenne sur 7 jours : ${fmtKwh(avg7.total)} / jour', style: TextStyle(color: dim, fontSize: 13)),
          ],
          const SizedBox(height: 14),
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

  Widget _heroFigure(String label, DayBar bar, Color white, Color dim, {bool partialHint = false}) {
    final v = bar.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        if (partialHint) const Icon(Icons.bolt, color: Brand.bolt, size: 18),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(color: dim, fontWeight: FontWeight.w600))),
      ]),
      const SizedBox(height: 2),
      Text(v == null ? '—' : fmtKwh(v.total),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: white, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
      Text(
        v == null
            ? 'pas encore de données'
            : bar.partial
                ? 'jusqu\'au dernier relevé'
                : 'HC ${fmtKwh(v.hc)} · HP ${fmtKwh(v.hp)}',
        style: TextStyle(color: dim, fontSize: 12),
      ),
    ]);
  }
}

/// Grille de chiffres clés.
class _KeyFigures extends StatelessWidget {
  final AppState state;
  const _KeyFigures({required this.state});

  @override
  Widget build(BuildContext context) {
    final stats = state.stats;
    final settings = state.settings;
    final m = stats.currentMonth();
    final avg30 = stats.averagePerDay(days: 30);
    final all = stats.averagePerDay();
    String cost(Consumption c) => fmtEur(c.hc * settings.priceHc! + c.hp * settings.priceHp!);
    final tiles = <(IconData, String, String, String?)>[
      if (avg30 != null) (Icons.calendar_month_outlined, 'Moyenne 30 jours', '${fmtKwh(avg30.total)} / j',
          avg30.hcShare == null ? null : '${fmtPct(avg30.hcShare!)} en heures creuses'),
      if (m != null && m.elapsedDays >= 1)
        (Icons.insights_outlined, 'Projection du mois', fmtKwh(m.projected.total),
            settings.hasPrices ? '≈ ${cost(m.projected)}' : 'sur ${m.periodDays} jours'),
      if (all != null) (Icons.all_inclusive, 'Depuis le début', '${fmtKwh(all.total)} / j',
          '${state.readings.length} relevés'),
      if (settings.hasPrices && avg30 != null)
        (Icons.euro, 'Coût moyen', '${cost(avg30)} / j', '≈ ${cost(avg30 * 365 / 12)} / mois'),
    ];
    if (tiles.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - 8) / 2;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (icon, label, value, sub) in tiles)
          SizedBox(
            width: w,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 20, color: scheme.primary),
                const SizedBox(height: 8),
                Text(label, style: t.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(value, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                if (sub != null) Text(sub, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ),
      ]);
    });
  }
}
