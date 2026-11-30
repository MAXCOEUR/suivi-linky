import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../format.dart';
import '../services/home_widget_service.dart';
import '../services/settings.dart';

class SettingsScreen extends StatelessWidget {
  final AppState state;
  const SettingsScreen({super.key, required this.state});

  AppSettings get _s => state.settings;

  AppSettings _copy() => _s.copy();

  Future<void> _pickTime(BuildContext context) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _s.reminderHour, minute: _s.reminderMinute),
    );
    if (t == null) return;
    await state.updateSettings(_copy()
      ..reminderHour = t.hour
      ..reminderMinute = t.minute);
  }

  Future<void> _editTarget(BuildContext context) async {
    final v = await _askNumber(context, 'Objectif de consommation', _s.targetPerDay, 'kWh / jour', 'ex. 15');
    if (v == null) return;
    await state.updateSettings(_copy()..targetPerDay = v.$1);
  }

  /// Renvoie null si annulé, (null,) si effacé, (valeur,) sinon.
  Future<(double?,)?> _askNumber(BuildContext context, String title, double? current, String suffix, String hint) async {
    final ctrl = TextEditingController(text: current?.toString().replaceAll('.', ',') ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: suffix, hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, ''), child: const Text('Effacer')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('OK')),
        ],
      ),
    );
    if (result == null) return null;
    return (result.trim().isEmpty ? null : parseNumber(result),);
  }

  Future<void> _editPrice(BuildContext context, {required bool hc}) async {
    final current = hc ? _s.priceHc : _s.priceHp;
    final ctrl = TextEditingController(text: current?.toString().replaceAll('.', ',') ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(hc ? 'Prix du kWh heures creuses' : 'Prix du kWh heures pleines'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: '€ / kWh', hintText: 'ex. 0,20'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, ''), child: const Text('Effacer')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('OK')),
        ],
      ),
    );
    if (result == null) return;
    final v = result.trim().isEmpty ? null : parseNumber(result);
    final s = _copy();
    if (hc) {
      s.priceHc = v;
    } else {
      s.priceHp = v;
    }
    await state.updateSettings(s);
  }

  Future<void> _export(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: state.exportCsv()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${state.readings.length} relevés copiés dans le presse-papiers. '
            'Collez-les dans une note ou un e-mail pour les sauvegarder.'),
      ));
    }
  }

  Future<void> _import(BuildContext context) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (!context.mounted) return;
    if (text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Le presse-papiers est vide.')));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Importer depuis le presse-papiers ?'),
        content: const Text('Les relevés actuels seront remplacés par ceux du texte copié '
            '(format : date;hc_kwh;hp_kwh;note).'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remplacer')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final n = await state.importCsv(text);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$n relevés importés.')));
      }
    } on FormatException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Import impossible : ${e.message}')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final time = '${_s.reminderHour.toString().padLeft(2, '0')}:${_s.reminderMinute.toString().padLeft(2, '0')}';
    return ListView(
      children: [
        const _Section('Rappel quotidien'),
        SwitchListTile(
          title: const Text('Me rappeler de faire le relevé'),
          subtitle: const Text('Pas de rappel si le relevé du jour est déjà fait'),
          value: _s.reminderEnabled,
          onChanged: (v) => state.updateSettings(_copy()..reminderEnabled = v),
        ),
        ListTile(
          enabled: _s.reminderEnabled,
          leading: const Icon(Icons.alarm),
          title: const Text('Heure du rappel'),
          trailing: Text(time, style: Theme.of(context).textTheme.titleMedium),
          onTap: () => _pickTime(context),
        ),
        const _Section('Widget'),
        ListTile(
          leading: const Icon(Icons.widgets_outlined),
          title: const Text('Ajouter le widget à l\'écran d\'accueil'),
          subtitle: const Text('Semaine en cours + bouton « + » pour un nouveau relevé'),
          onTap: () async {
            final ok = await HomeWidgetService.requestPin();
            if (!ok && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('Votre lanceur ne permet pas l\'ajout direct. Faites un appui long sur '
                    'l\'écran d\'accueil → Widgets → « Suivi Linky ».'),
              ));
            }
          },
        ),
        const _Section('Tarifs (facultatif)'),
        ListTile(
          leading: const Icon(Icons.nightlight_outlined),
          title: const Text('Prix heures creuses'),
          subtitle: Text(_s.priceHc == null ? 'Non renseigné' : '${_s.priceHc.toString().replaceAll('.', ',')} € / kWh'),
          onTap: () => _editPrice(context, hc: true),
        ),
        ListTile(
          leading: const Icon(Icons.wb_sunny_outlined),
          title: const Text('Prix heures pleines'),
          subtitle: Text(_s.priceHp == null ? 'Non renseigné' : '${_s.priceHp.toString().replaceAll('.', ',')} € / kWh'),
          onTap: () => _editPrice(context, hc: false),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('Renseignez les deux prix pour afficher un coût estimé (hors abonnement).',
              style: TextStyle(fontSize: 12)),
        ),
        const _Section('Objectif'),
        ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: const Text('Objectif de consommation'),
          subtitle: Text(_s.targetPerDay == null
              ? 'Non renseigné'
              : '${_s.targetPerDay.toString().replaceAll('.', ',')} kWh / jour (ligne sur les graphiques semaine et mois)'),
          onTap: () => _editTarget(context),
        ),
        const _Section('Sauvegarde'),
        ListTile(
          leading: const Icon(Icons.upload),
          title: const Text('Exporter les relevés'),
          subtitle: const Text('Copie un texte CSV dans le presse-papiers'),
          onTap: () => _export(context),
        ),
        ListTile(
          leading: const Icon(Icons.download),
          title: const Text('Importer des relevés'),
          subtitle: const Text('Depuis un texte CSV copié (remplace les données)'),
          onTap: () => _import(context),
        ),
        const _Section('À propos'),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 32),
          child: Text(
            'Toutes les données restent sur ce téléphone, l\'application n\'utilise pas Internet.\n\n'
            'Les jours sans relevé sont estimés en répartissant régulièrement la consommation '
            'entre les deux relevés qui les entourent : le total reste exact, seule la '
            'répartition jour par jour est lissée.',
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  const _Section(this.title);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                )),
      );
}
