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

  Future<void> update(ConsumptionStats stats, Reading? last) async {
    try {
      final now = DateTime.now();
      final week = stats.currentWeek(now);
      final ws = startOfWeek(now);
      String total, detail, change = '';
      var up = false;
      if (week == null) {
        total = '—';
        detail = last == null ? 'Aucun relevé' : 'Pas encore de relevé cette semaine';
      } else {
        total = fmtKwh(week.total.total);
        final share = week.total.hcShare;
        detail = '${fmtKwh(week.dailyAverage.total)} / j'
            '${share != null ? ' · HC ${fmtPct(share)}' : ''}';
        final c = stats.changeVs(week.dailyAverage, addDays(ws, -7), ws);
        if (c != null) {
          change = '${fmtChange(c)} vs sem. dern.';
          up = c > 0;
        }
      }
      await HomeWidget.saveWidgetData('week_title', 'Semaine du ${fmtDayShort(ws)}');
      await HomeWidget.saveWidgetData('week_total', total);
      await HomeWidget.saveWidgetData('week_detail', detail);
      await HomeWidget.saveWidgetData('week_change', change);
      await HomeWidget.saveWidgetData('week_change_up', up);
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
