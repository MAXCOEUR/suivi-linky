// Rend chaque écran avec des données fictives. Avec SCREENSHOTS=1, enregistre
// aussi des captures PNG dans build/screenshots (pour la doc).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:linky_suivi/app_state.dart';
import 'package:linky_suivi/data/reading.dart';
import 'package:linky_suivi/data/reading_repository.dart';
import 'package:linky_suivi/main.dart';
import 'package:linky_suivi/services/notification_service.dart';
import 'package:linky_suivi/services/settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryRepo extends ReadingRepository {
  final List<Reading> items;
  MemoryRepo(this.items);
  @override
  Future<List<Reading>> all() async => [...items]..sort((a, b) => a.at.compareTo(b.at));
  @override
  Future<int> insert(Reading r) async {
    items.add(r.copyWith(id: items.length + 1));
    return items.length;
  }
}

class NoNotifications extends NotificationService {
  @override
  Future<void> init() async {}
  @override
  Future<void> cancelAll() async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> schedule({required int hour, required int minute, required bool readingDoneToday}) async {}
}

List<Reading> sample() {
  final out = <Reading>[];
  var hc = 15230.0, hp = 22410.0;
  final start = DateTime.now().subtract(const Duration(days: 75));
  var id = 1;
  for (var i = 0; i <= 75; i++) {
    final day = DateTime(start.year, start.month, start.day + i, 20, (i * 7) % 50);
    final winter = 1 + i / 150;
    hc += (4.5 + (i % 5) * 0.6) * winter;
    hp += (5.5 + (i % 3) * 1.1) * winter;
    // quelques jours oubliés
    if (i % 9 == 4 || i % 13 == 7 || (i > 30 && i < 35)) continue;
    out.add(Reading(id: id++, at: day, hc: double.parse(hc.toStringAsFixed(1)), hp: double.parse(hp.toStringAsFixed(1)),
        note: i == 60 ? 'Nouveau radiateur' : i == 40 ? 'Retour de vacances' : null));
  }
  return out;
}

Future<void> loadFonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter'}/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
    final file = File('$dir/$f');
    if (file.existsSync()) roboto.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  }
  await roboto.load();
  final icons = File('$dir/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await l.load();
  }
}

void main() {
  final shots = Platform.environment['SCREENSHOTS'] == '1';

  setUpAll(() async {
    Intl.defaultLocale = 'fr_FR';
    await initializeDateFormatting('fr_FR');
    if (shots) await loadFonts();
  });

  Future<void> capture(WidgetTester tester, String name) async {
    final ex = tester.takeException();
    if (ex != null) fail('Erreur de rendu avant « $name » : $ex');
    if (!shots) return;
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    final img = await tester.runAsync(() async {
      final i = await boundary.toImage(pixelRatio: 2);
      return i.toByteData(format: ui.ImageByteFormat.png);
    });
    Directory('build/screenshots').createSync(recursive: true);
    File('build/screenshots/$name.png').writeAsBytesSync(img!.buffer.asUint8List());
  }

  testWidgets('tous les écrans s\'affichent sans erreur', (tester) async {
    SharedPreferences.setMockInitialValues({'priceHc': 0.2068, 'priceHp': 0.2700, 'targetPerDay': 16.0});
    if (shots) debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final state = AppState(repo: MemoryRepo(sample()), notifications: NoNotifications());
    await tester.runAsync(() => state.load());
    await tester.pumpWidget(RepaintBoundary(key: const ValueKey('shot'), child: LinkyApp(state: state)));
    await tester.pumpAndSettle();
    expect(find.text('Suivi Linky'), findsWidgets);
    await capture(tester, '1_accueil');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await tester.pumpAndSettle();
    await capture(tester, '1b_accueil_suite');

    // Comparaison + navigation sur la carte semaine de l'accueil.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 700));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Comparer à la semaine').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Comparer à la semaine').first);
    await tester.pumpAndSettle();
    await capture(tester, '1c_accueil_compare');
    await tester.ensureVisible(find.byTooltip('Précédente').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Précédente').first);
    await tester.pumpAndSettle();
    expect(find.text('Semaine dernière'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 700));
    await tester.pumpAndSettle();

    for (final (label, name) in [('Graphiques', '2_graph_semaine'), ('Relevés', '4_releves'), ('Réglages', '5_reglages')]) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      await capture(tester, name);
      if (label == 'Graphiques') {
        await tester.tap(find.text('Mois').first);
        await tester.pumpAndSettle();
        await capture(tester, '3_graph_mois');
        await tester.tap(find.text('Année'));
        await tester.pumpAndSettle();
        await capture(tester, '3b_graph_annee');
      }
    }

    await tester.tap(find.text('Relevés').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Relevé'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau relevé'), findsOneWidget);
    await capture(tester, '6_saisie');
    expect(tester.takeException(), isNull);
  });

  testWidgets('thème sombre', (tester) async {
    SharedPreferences.setMockInitialValues({'targetPerDay': 16.0});
    if (shots) debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final state = AppState(repo: MemoryRepo(sample()), notifications: NoNotifications());
    await tester.runAsync(() => state.load());
    await tester.pumpWidget(RepaintBoundary(key: const ValueKey('shot'), child: LinkyApp(state: state)));
    await tester.pumpAndSettle();
    await capture(tester, '7_sombre_accueil');
    await tester.tap(find.text('Graphiques').last);
    await tester.pumpAndSettle();
    await capture(tester, '8_sombre_semaine');
  });

  testWidgets('écran d\'accueil vide', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(repo: MemoryRepo([]), notifications: NoNotifications());
    await tester.runAsync(() => state.load());
    await tester.pumpWidget(LinkyApp(state: state));
    await tester.pumpAndSettle();
    expect(find.text('Premier relevé'), findsOneWidget);
    expect(state.settings.reminderEnabled, isTrue);
    expect(AppSettings().reminderHour, 20);
  });
}
