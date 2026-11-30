import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:async';

import 'package:home_widget/home_widget.dart';

import 'app_state.dart';
import 'services/home_widget_service.dart';
import 'theme.dart';
import 'screens/charts_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/reading_form_screen.dart';
import 'screens/readings_screen.dart';
import 'screens/settings_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'fr_FR';
  await initializeDateFormatting('fr_FR');
  final state = AppState(homeWidget: HomeWidgetService());
  runApp(LinkyApp(state: state));
  await state.load();
}

class LinkyApp extends StatelessWidget {
  final AppState state;
  const LinkyApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Suivi Linky',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      locale: const Locale('fr', 'FR'),
      supportedLocales: const [Locale('fr', 'FR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: HomeShell(state: state),
    );
  }
}

class HomeShell extends StatefulWidget {
  final AppState state;
  const HomeShell({super.key, required this.state});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  StreamSubscription<Uri?>? _widgetSub;

  @override
  void initState() {
    super.initState();
    if (widget.state.homeWidget != null) _listenWidget();
  }

  /// Bouton « + » du widget d'écran d'accueil → formulaire de saisie.
  Future<void> _listenWidget() async {
    try {
      _onWidgetUri(await HomeWidget.initiallyLaunchedFromHomeWidget());
      _widgetSub = HomeWidget.widgetClicked.listen(_onWidgetUri);
    } catch (e) {
      debugPrint('Widget indisponible : $e');
    }
  }

  void _onWidgetUri(Uri? uri) {
    if (!HomeWidgetService.isNewReadingUri(uri) || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    _newReading();
  }

  @override
  void dispose() {
    _widgetSub?.cancel();
    super.dispose();
  }

  Future<void> _newReading() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ReadingFormScreen(state: widget.state),
        fullscreenDialog: true,
      ));

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        if (!s.loaded) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final pages = [
          DashboardScreen(state: s, onNewReading: _newReading),
          ChartsScreen(state: s),
          ReadingsScreen(state: s),
          SettingsScreen(state: s),
        ];
        const titles = ['Suivi Linky', 'Graphiques', 'Relevés', 'Réglages'];
        return Scaffold(
          appBar: AppBar(
            title: Row(children: [
              if (_tab == 0) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset('assets/icon.png', width: 32, height: 32),
                ),
                const SizedBox(width: 12),
              ],
              Flexible(child: Text(titles[_tab], overflow: TextOverflow.ellipsis)),
            ]),
          ),
          body: pages[_tab],
          floatingActionButton: _tab <= 2
              ? FloatingActionButton.extended(
                  onPressed: _newReading,
                  icon: const Icon(Icons.add),
                  label: const Text('Relevé'),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Accueil'),
              NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Graphiques'),
              NavigationDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt), label: 'Relevés'),
              NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Réglages'),
            ],
          ),
        );
      },
    );
  }
}
