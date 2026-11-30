import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Rappel quotidien local (aucun serveur). On programme les 14 prochains
/// jours à l'avance, en sautant aujourd'hui si un relevé a déjà été fait :
/// pas de rappel inutile. La liste est reprogrammée à chaque ouverture de
/// l'app et à chaque relevé.
class NotificationService {
  static const _daysAhead = 14;
  static const _baseId = 100;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      final local = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(local.identifier));
    } catch (e) {
      debugPrint('Fuseau horaire non détecté, Europe/Paris utilisé : $e');
      tz.setLocalLocation(tz.getLocation('Europe/Paris'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _ready = true;
  }

  Future<bool> requestPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }

  Future<void> cancelAll() async {
    for (var i = 0; i <= _daysAhead; i++) {
      await _plugin.cancel(id: _baseId + i);
    }
  }

  Future<void> schedule({
    required int hour,
    required int minute,
    required bool readingDoneToday,
  }) async {
    if (!_ready) await init();
    await cancelAll();
    final now = tz.TZDateTime.now(tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'rappel_releve',
        'Rappel de relevé',
        channelDescription: 'Rappel quotidien pour relever le compteur Linky',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
    );
    for (var i = 0; i <= _daysAhead; i++) {
      final when = tz.TZDateTime(
          tz.local, now.year, now.month, now.day + i, hour, minute);
      if (!when.isAfter(now)) continue;
      if (i == 0 && readingDoneToday) continue;
      await _plugin.zonedSchedule(
        id: _baseId + i,
        scheduledDate: when,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Relevé Linky',
        body: 'Pensez à noter les index heures creuses / heures pleines.',
      );
    }
  }
}
