import 'package:shared_preferences/shared_preferences.dart';

/// Réglages de l'application, stockés localement.
class AppSettings {
  bool reminderEnabled;
  int reminderHour;
  int reminderMinute;

  /// Prix du kWh (€). null = non renseigné, les coûts ne sont pas affichés.
  double? priceHc;
  double? priceHp;

  /// Objectif de consommation moyenne (kWh / jour), facultatif.
  double? targetPerDay;

  AppSettings({
    this.reminderEnabled = true,
    this.reminderHour = 20,
    this.reminderMinute = 0,
    this.priceHc,
    this.priceHp,
    this.targetPerDay,
  });

  AppSettings copy() => AppSettings(
        reminderEnabled: reminderEnabled,
        reminderHour: reminderHour,
        reminderMinute: reminderMinute,
        priceHc: priceHc,
        priceHp: priceHp,
        targetPerDay: targetPerDay,
      );

  bool get hasPrices => priceHc != null && priceHp != null;

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return AppSettings(
      reminderEnabled: p.getBool('reminderEnabled') ?? true,
      reminderHour: p.getInt('reminderHour') ?? 20,
      reminderMinute: p.getInt('reminderMinute') ?? 0,
      priceHc: p.getDouble('priceHc'),
      priceHp: p.getDouble('priceHp'),
      targetPerDay: p.getDouble('targetPerDay'),
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('reminderEnabled', reminderEnabled);
    await p.setInt('reminderHour', reminderHour);
    await p.setInt('reminderMinute', reminderMinute);
    for (final (key, v) in [('priceHc', priceHc), ('priceHp', priceHp), ('targetPerDay', targetPerDay)]) {
      if (v == null) {
        await p.remove(key);
      } else {
        await p.setDouble(key, v);
      }
    }
  }
}
