import 'package:shared_preferences/shared_preferences.dart';

/// Réglages de l'application, stockés localement.
class AppSettings {
  bool reminderEnabled;
  int reminderHour;
  int reminderMinute;

  /// Prix du kWh (€). null = non renseigné, les coûts ne sont pas affichés.
  double? priceHc;
  double? priceHp;

  AppSettings({
    this.reminderEnabled = true,
    this.reminderHour = 20,
    this.reminderMinute = 0,
    this.priceHc,
    this.priceHp,
  });

  bool get hasPrices => priceHc != null && priceHp != null;

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return AppSettings(
      reminderEnabled: p.getBool('reminderEnabled') ?? true,
      reminderHour: p.getInt('reminderHour') ?? 20,
      reminderMinute: p.getInt('reminderMinute') ?? 0,
      priceHc: p.getDouble('priceHc'),
      priceHp: p.getDouble('priceHp'),
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('reminderEnabled', reminderEnabled);
    await p.setInt('reminderHour', reminderHour);
    await p.setInt('reminderMinute', reminderMinute);
    if (priceHc == null) {
      await p.remove('priceHc');
    } else {
      await p.setDouble('priceHc', priceHc!);
    }
    if (priceHp == null) {
      await p.remove('priceHp');
    } else {
      await p.setDouble('priceHp', priceHp!);
    }
  }
}
