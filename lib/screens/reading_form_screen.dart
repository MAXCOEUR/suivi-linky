import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/reading.dart';
import '../format.dart';

/// Saisie ou modification d'un relevé.
class ReadingFormScreen extends StatefulWidget {
  final AppState state;
  final Reading? existing;
  const ReadingFormScreen({super.key, required this.state, this.existing});

  @override
  State<ReadingFormScreen> createState() => _ReadingFormScreenState();
}

class _ReadingFormScreenState extends State<ReadingFormScreen> {
  final _form = GlobalKey<FormState>();
  late DateTime _at;
  late final TextEditingController _hc;
  late final TextEditingController _hp;
  late final TextEditingController _note;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _at = e?.at ?? DateTime.now();
    _hc = TextEditingController(text: e == null ? '' : fmtIndex(e.hc).replaceAll(RegExp(r'\s'), ''));
    _hp = TextEditingController(text: e == null ? '' : fmtIndex(e.hp).replaceAll(RegExp(r'\s'), ''));
    _note = TextEditingController(text: e?.note ?? '');
  }

  @override
  void dispose() {
    _hc.dispose();
    _hp.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _at,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d != null) {
      setState(() => _at = DateTime(d.year, d.month, d.day, _at.hour, _at.minute));
    }
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_at));
    if (t != null) {
      setState(() => _at = DateTime(_at.year, _at.month, _at.day, t.hour, t.minute));
    }
  }

  String? _validateNumber(String? v) {
    if (v == null || v.trim().isEmpty) return 'Obligatoire';
    final n = parseNumber(v);
    if (n == null) return 'Nombre invalide';
    if (n < 0) return 'Doit être positif';
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final r = Reading(
      id: widget.existing?.id,
      at: _at,
      hc: parseNumber(_hc.text)!,
      hp: parseNumber(_hp.text)!,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    );

    // Contrôle de cohérence : les index ne font que monter.
    final (before, after) = widget.state.neighbours(r.at, excludeId: r.id);
    final problems = <String>[];
    if (before != null && (r.hc < before.hc || r.hp < before.hp)) {
      problems.add('Un index est plus petit que celui du relevé du ${fmtDateTime(before.at)} '
          '(HC ${fmtIndex(before.hc)}, HP ${fmtIndex(before.hp)}).');
    }
    if (after != null && (r.hc > after.hc || r.hp > after.hp)) {
      problems.add('Un index est plus grand que celui du relevé suivant du ${fmtDateTime(after.at)} '
          '(HC ${fmtIndex(after.hc)}, HP ${fmtIndex(after.hp)}).');
    }
    if (before != null) {
      final days = r.at.difference(before.at).inMinutes / 1440;
      final delta = (r.hc - before.hc) + (r.hp - before.hp);
      if (days >= 0.25 && delta / days > 150) {
        problems.add('Cela fait ${fmtKwh(delta / days)} par jour depuis le relevé précédent, '
            'ce qui semble beaucoup. Vérifiez la saisie (inversion HC/HP, virgule…).');
      }
    }
    if (problems.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Relevé inhabituel'),
          content: Text(problems.join('\n\n')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Corriger')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Enregistrer quand même')),
          ],
        ),
      );
      if (ok != true) return;
    }

    setState(() => _saving = true);
    await widget.state.save(r);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer ce relevé ?'),
        content: Text(fmtDateTime(widget.existing!.at)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _saving = true);
    await widget.state.delete(widget.existing!);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final last = widget.state.last;
    final showHint = widget.existing == null && last != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Nouveau relevé' : 'Modifier le relevé'),
        actions: [
          if (widget.existing != null)
            IconButton(
              tooltip: 'Supprimer',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
            ),
          TextButton(onPressed: _saving ? null : _save, child: const Text('Enregistrer')),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today),
                  label: Text(fmtDate(_at)),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.access_time),
                label: Text('${_at.hour.toString().padLeft(2, '0')}:${_at.minute.toString().padLeft(2, '0')}'),
              ),
            ]),
            const SizedBox(height: 16),
            TextFormField(
              controller: _hc,
              autofocus: widget.existing == null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Index heures creuses (kWh)',
                helperText: showHint ? 'Précédent : ${fmtIndex(last.hc)}' : null,
                prefixIcon: const Icon(Icons.nightlight_outlined),
                border: const OutlineInputBorder(),
              ),
              validator: _validateNumber,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _hp,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Index heures pleines (kWh)',
                helperText: showHint ? 'Précédent : ${fmtIndex(last.hp)}' : null,
                prefixIcon: const Icon(Icons.wb_sunny_outlined),
                border: const OutlineInputBorder(),
              ),
              validator: _validateNumber,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'Note (facultatif)',
                hintText: 'ex. vacances, lessive, chauffage…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: const Padding(padding: EdgeInsets.all(12), child: Text('Enregistrer')),
            ),
            const SizedBox(height: 16),
            Text(
              'Sur le Linky, faites défiler l\'affichage avec la touche « + » : '
              '« Index HC » (heures creuses) puis « Index HP » (heures pleines), en kWh.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
