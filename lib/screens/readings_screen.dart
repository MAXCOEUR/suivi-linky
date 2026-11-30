import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/reading.dart';
import '../format.dart';
import 'reading_form_screen.dart';

/// Historique des relevés, du plus récent au plus ancien.
class ReadingsScreen extends StatelessWidget {
  final AppState state;
  const ReadingsScreen({super.key, required this.state});

  Future<bool> _confirmDelete(BuildContext context, Reading r) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Supprimer ce relevé ?'),
          content: Text(fmtDateTime(r.at)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer')),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final list = state.readings;
    if (list.isEmpty) {
      return const Center(child: Text('Aucun relevé'));
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: list.length + 1,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text('Touchez un relevé pour le modifier, glissez-le vers la gauche pour le supprimer.',
                style: Theme.of(context).textTheme.bodySmall),
          );
        }
        final idx = list.length - i;
        final r = list[idx];
        final prev = idx > 0 ? list[idx - 1] : null;
        String? delta;
        if (prev != null) {
          final days = r.at.difference(prev.at).inMinutes / 1440;
          final d = (r.hc - prev.hc) + (r.hp - prev.hp);
          delta = '+${fmtKwh(d)} en ${days.toStringAsFixed(1).replaceAll('.', ',')} j'
              '${days > 0 ? ' (${fmtKwh(d / days)} / j)' : ''}';
        }
        return Dismissible(
          key: ValueKey(r.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Theme.of(context).colorScheme.errorContainer,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            child: const Icon(Icons.delete),
          ),
          confirmDismiss: (_) => _confirmDelete(context, r),
          onDismissed: (_) => state.delete(r),
          child: ListTile(
            title: Text(fmtDateTime(r.at)),
            subtitle: Text([
              'HC ${fmtIndex(r.hc)} · HP ${fmtIndex(r.hp)}',
              ?delta,
              ?r.note,
            ].join('\n')),
            isThreeLine: delta != null || r.note != null,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ReadingFormScreen(state: state, existing: r),
              fullscreenDialog: true,
            )),
          ),
        );
      },
    );
  }
}
