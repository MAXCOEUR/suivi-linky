import 'package:flutter/foundation.dart';

import 'data/csv_codec.dart';
import 'data/reading.dart';
import 'data/reading_repository.dart';
import 'services/home_widget_service.dart';
import 'services/notification_service.dart';
import 'services/settings.dart';
import 'stats/consumption_stats.dart';

/// État global de l'application : relevés, réglages, statistiques.
class AppState extends ChangeNotifier {
  final ReadingRepository repo;
  final NotificationService notifications;
  final HomeWidgetService? homeWidget;

  AppState({ReadingRepository? repo, NotificationService? notifications, this.homeWidget})
      : repo = repo ?? ReadingRepository(),
        notifications = notifications ?? NotificationService();

  List<Reading> readings = const [];
  AppSettings settings = AppSettings();
  ConsumptionStats stats = ConsumptionStats(const []);
  bool loaded = false;

  Reading? get last => readings.isEmpty ? null : readings.last;

  bool get readingDoneToday {
    final l = last;
    if (l == null) return false;
    final now = DateTime.now();
    return l.at.year == now.year && l.at.month == now.month && l.at.day == now.day;
  }

  Future<void> load() async {
    settings = await AppSettings.load();
    await _reload();
    loaded = true;
    notifyListeners();
    await _reschedule();
  }

  Future<void> _reload() async {
    readings = await repo.all();
    stats = ConsumptionStats(readings);
  }

  Future<void> save(Reading r) async {
    if (r.id == null) {
      await repo.insert(r);
    } else {
      await repo.update(r);
    }
    await _reload();
    notifyListeners();
    await _reschedule();
  }

  Future<void> delete(Reading r) async {
    if (r.id == null) return;
    await repo.delete(r.id!);
    await _reload();
    notifyListeners();
    await _reschedule();
  }

  Future<void> updateSettings(AppSettings s) async {
    settings = s;
    await s.save();
    notifyListeners();
    if (s.reminderEnabled) await notifications.requestPermission();
    await _reschedule();
  }

  String exportCsv() => CsvCodec.encode(readings);

  /// Remplace les relevés par ceux du CSV. Renvoie le nombre importé.
  Future<int> importCsv(String csv) async {
    final list = CsvCodec.decode(csv);
    await repo.replaceAll(list);
    await _reload();
    notifyListeners();
    await _reschedule();
    return list.length;
  }

  Future<void> _reschedule() async {
    await homeWidget?.update(stats, last, target: settings.targetPerDay);
    try {
      if (settings.reminderEnabled) {
        await notifications.schedule(
          hour: settings.reminderHour,
          minute: settings.reminderMinute,
          readingDoneToday: readingDoneToday,
        );
      } else {
        await notifications.init();
        await notifications.cancelAll();
      }
    } catch (e) {
      debugPrint('Programmation du rappel impossible : $e');
    }
  }

  /// Relevés voisins (pour vérifier la cohérence d'une saisie).
  (Reading?, Reading?) neighbours(DateTime at, {int? excludeId}) {
    Reading? before, after;
    for (final r in readings) {
      if (r.id != null && r.id == excludeId) continue;
      if (!r.at.isAfter(at)) {
        before = r;
      } else {
        after ??= r;
      }
    }
    return (before, after);
  }
}
