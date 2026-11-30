import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../services/settings.dart';
import '../stats/consumption_stats.dart';

const hcColor = Color(0xFF6366F1); // heures creuses : indigo (nuit)
const hpColor = Color(0xFFF59E0B); // heures pleines : ambre (jour)

/// Carte « titre + total + détail HC/HP (+ coût) ».
class ConsumptionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Consumption? value;
  final AppSettings settings;
  final String unitSuffix;
  final IconData? icon;

  const ConsumptionCard({
    this.icon,
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.settings,
    this.unitSuffix = '',
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              if (icon != null) ...[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 18, color: Theme.of(context).colorScheme.onPrimaryContainer),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  if (subtitle != null) Text(subtitle!, style: t.bodySmall),
                ]),
              ),
            ]),
            const SizedBox(height: 8),
            if (v == null)
              Text('Pas assez de relevés', style: t.bodyMedium)
            else ...[
              Text('${fmtKwh(v.total)}$unitSuffix',
                  style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5)),
              const SizedBox(height: 8),
              HcHpBar(value: v),
              const SizedBox(height: 6),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  _legend(hcColor, 'HC ${fmtKwh(v.hc)}'),
                  _legend(hpColor, 'HP ${fmtKwh(v.hp)}'),
                ],
              ),
              if (settings.hasPrices) ...[
                const SizedBox(height: 6),
                Text(
                  'Coût estimé : ${fmtEur(v.hc * settings.priceHc! + v.hp * settings.priceHp!)}$unitSuffix',
                  style: t.bodyMedium,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _legend(Color c, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label),
        ],
      );
}

/// Barre horizontale de répartition HC / HP.
class HcHpBar extends StatelessWidget {
  final Consumption value;
  const HcHpBar({super.key, required this.value});

  @override
  Widget build(BuildContext context) {
    final share = value.hcShare;
    if (share == null) return const SizedBox.shrink();
    final hcFlex = (share * 1000).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 10,
        child: Row(children: [
          if (hcFlex > 0) Expanded(flex: hcFlex, child: Container(color: hcColor)),
          if (hcFlex < 1000) Expanded(flex: 1000 - hcFlex, child: Container(color: hpColor)),
        ]),
      ),
    );
  }
}

/// Pastille de variation : rouge si la conso augmente, verte si elle baisse.
class ChangeChip extends StatelessWidget {
  final double change;
  const ChangeChip({super.key, required this.change});

  @override
  Widget build(BuildContext context) {
    final up = change > 0.005;
    final down = change < -0.005;
    final color = up ? const Color(0xFFD32F2F) : down ? const Color(0xFF388E3C) : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(up ? Icons.trending_up : down ? Icons.trending_down : Icons.trending_flat, size: 16, color: color),
        const SizedBox(width: 4),
        Text(fmtChange(change), style: TextStyle(color: color, fontWeight: FontWeight.bold)),
      ]),
    );
  }
}
