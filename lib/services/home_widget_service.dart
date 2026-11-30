import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../format.dart';
import '../stats/consumption_stats.dart';
import '../data/reading.dart';

/// Met à jour le widget Android « semaine en cours ».
class HomeWidgetService {
  static const _provider = 'fr.maxence.linky_suivi.WeekWidgetProvider';

  /// URI reçue quand on touche le bouton « + » du widget.
  static bool isNewReadingUri(Uri? uri) => uri?.host == 'new';

  /// Données des 12 dernières semaines pour le widget (JSON).
  static List<Map<String, Object?>> buildWeeks(ConsumptionStats stats, {double? target}) {
    final weeks = stats.weeksWithData();
    final out = <Map<String, Object?>>[];
    for (final ws in weeks.skip(weeks.length > 12 ? weeks.length - 12 : 0)) {
      final bars = stats.dayBars(ws, 7);
      final total = bars.fold(Consumption.zero, (a, b) => b.value == null ? a : a + b.value!);
      final we = addDays(ws, 7);
      final covered = stats.coverage(ws, we) * 7;
      final avg = covered >= 0.5 ? total / covered : null;
      double? change;
      if (stats.lastAt!.isBefore(we)) {
        change = stats.samePoint(ws, addDays(ws, -7))?.change;
      } else if (avg != null) {
        change = stats.changeVs(avg, addDays(ws, -7), ws);
      }
      final share = total.hcShare;
      out.add({
        'start': '${ws.year.toString().padLeft(4, '0')}-${ws.month.toString().padLeft(2, '0')}-${ws.day.toString().padLeft(2, '0')}',
        'title': _weekTitle(ws),
        'total': fmtKwh(total.total),
        'detail': [
          if (avg != null) '${fmtKwh(avg.total)} / j',
          if (share != null) 'HC ${fmtPct(share)}',
        ].join(' · '),
        'change': change == null ? '' : '${fmtChange(change)} vs sem. d\'avant',
        'up': (change ?? 0) > 0,
        'target': target ?? 0,
        'hc': [for (final b in bars) b.value?.hc ?? 0],
        'hp': [for (final b in bars) b.value?.hp ?? 0],
        'flag': [for (final b in bars) b.value == null ? 0 : (b.partial || b.estimated) ? 2 : 1],
      });
    }
    return out;
  }

  static String _weekTitle(DateTime monday) {
    final sunday = addDays(monday, 6);
    const months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
    return monday.month == sunday.month
        ? 'Semaine du ${monday.day} au ${sunday.day} ${months[sunday.month - 1]}'
        : 'Semaine du ${monday.day} ${months[monday.month - 1]} au ${sunday.day} ${months[sunday.month - 1]}';
  }

  Future<void> update(ConsumptionStats stats, Reading? last, {double? target}) async {
    try {
      final weeks = stats.hasData ? buildWeeks(stats, target: target) : const <Map<String, Object?>>[];
      await HomeWidget.saveWidgetData('weeks_json', jsonEncode(weeks));
      await HomeWidget.saveWidgetData(
          'last_reading', last == null ? '' : 'Dernier relevé : ${fmtDateTime(last.at)}');
      await HomeWidget.updateWidget(qualifiedAndroidName: _provider);
    } catch (e) {
      debugPrint('Widget non mis à jour : $e');
    }
  }

  /// Demande au lanceur d'ajouter le widget sur l'écran d'accueil.
  /// Renvoie false si le lanceur ne le permet pas.
  static Future<bool> requestPin() async {
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) return false;
      await HomeWidget.requestPinWidget(qualifiedAndroidName: _provider);
      return true;
    } catch (e) {
      debugPrint('Ajout du widget impossible : $e');
      return false;
    }
  }
}
