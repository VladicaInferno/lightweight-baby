import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'cloud/drive_backup.dart';
import 'health/health_sync.dart';
import 'notifications.dart';
import 'onboarding/welcome.dart';
import 'screens/body_weight.dart';
import 'screens/food.dart';
import 'screens/home.dart';
import 'screens/progress.dart';
import 'screens/settings.dart';
import 'screens/splash.dart';
import 'store.dart';
import 'theme.dart';
import 'torso_icon.dart';
import 'l10n.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  initializeDateFormatting();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const LightweightBabyApp());
}

class LightweightBabyApp extends StatelessWidget {
  const LightweightBabyApp({super.key});

  static String? _lastLang;

  /// Marks every element below [context] dirty. Needed after a language
  /// switch: const widgets (and widgets that do not listen to the store)
  /// are otherwise skipped by the rebuild and keep showing the old language.
  static void _rebuildAll(BuildContext context) {
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    if (context.mounted) (context as Element).visitChildren(mark);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds when the language changes in Settings.
    return ListenableBuilder(
      listenable: AppStore.instance,
      builder: (context, _) {
        final lang = AppStore.instance.settings.language;
        Intl.defaultLocale = dateLocale;
        if (_lastLang != null && _lastLang != lang) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _rebuildAll(context),
          );
        }
        _lastLang = lang;
        return MaterialApp(
          title: 'Lightweight Baby',
          navigatorKey: navigatorKey,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          darkTheme: buildTheme(),
          themeMode: ThemeMode.dark,
          locale: Locale(lang),
          supportedLocales: const [Locale('en'), Locale('uk')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const SplashGate(),
        );
      },
    );
  }
}

/// Plays the intro while data loads, then shows the app.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key});
  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _introDone = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await Future.wait([
      AppStore.instance.load(),
      Future.delayed(const Duration(milliseconds: 1700)),
    ]);
    // notifications are not critical for startup
    Reminders.init()
        .then((_) {
          final s = AppStore.instance.settings;
          if (s.reminderOn) {
            Reminders.schedule(s.reminderHour, s.reminderMinute);
          }
        })
        .catchError((Object e) {
          debugPrint('Reminder init failed: $e');
        });
    DriveBackup.instance.start().catchError((Object e) {
      debugPrint('Drive backup start failed: $e');
    });
    HealthSync.instance.start().catchError((Object e) {
      debugPrint('Health Connect start failed: $e');
    });
    if (mounted) setState(() => _introDone = true);
  }

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (!_introDone) {
      child = const SplashScreen();
    } else if (!AppStore.instance.settings.onboarded) {
      child = WelcomeFlow(
        key: const ValueKey('welcome'),
        onDone: () => setState(() {}),
      );
    } else {
      child = const HomeShell();
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      child: child,
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    Reminders.openWeighIn.addListener(_onWeighIn);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onWeighIn());
  }

  @override
  void dispose() {
    Reminders.openWeighIn.removeListener(_onWeighIn);
    super.dispose();
  }

  void _onWeighIn() {
    if (!Reminders.openWeighIn.value || !mounted) return;
    Reminders.openWeighIn.value = false;
    setState(() => _tab = 3);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) logBodyWeight(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppStore.instance,
      builder: (context, _) => Scaffold(
        body: IndexedStack(
          index: _tab,
          // Not const on purpose: the tabs must rebuild when the store changes
          // (a const child is skipped by the rebuild, so new data never showed).
          // ignore: prefer_const_constructors, prefer_const_literals_to_create_immutables
          children: [
            // ignore: prefer_const_constructors
            HomeScreen(),
            // ignore: prefer_const_constructors
            ProgressScreen(),
            // ignore: prefer_const_constructors
            FoodScreen(),
            // ignore: prefer_const_constructors
            BodyWeightScreen(),
            // ignore: prefer_const_constructors
            SettingsScreen(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            NavigationDestination(
              icon: Icon(Icons.fitness_center_outlined),
              selectedIcon: Icon(Icons.fitness_center),
              label: tr('Train'),
            ),
            NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights),
              label: tr('Progress'),
            ),
            NavigationDestination(
              icon: Icon(Icons.restaurant_outlined),
              selectedIcon: Icon(Icons.restaurant),
              label: tr('Food'),
            ),
            NavigationDestination(
              icon: TorsoIcon(),
              selectedIcon: TorsoIcon(filled: true),
              label: tr('Body'),
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune),
              label: appLang == 'uk' ? 'Опції' : 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
