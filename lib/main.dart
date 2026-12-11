import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'cloud/drive_backup.dart';
import 'health/health_sync.dart';
import 'notifications.dart';
import 'screens/body_weight.dart';
import 'screens/food.dart';
import 'screens/home.dart';
import 'screens/progress.dart';
import 'screens/settings.dart';
import 'screens/splash.dart';
import 'store.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lightweight Baby',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      darkTheme: buildTheme(),
      themeMode: ThemeMode.dark,
      home: const SplashGate(),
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
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      child: _introDone ? const HomeShell() : const SplashScreen(),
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
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.fitness_center_outlined),
              selectedIcon: Icon(Icons.fitness_center),
              label: 'Train',
            ),
            NavigationDestination(
              icon: Icon(Icons.insights_outlined),
              selectedIcon: Icon(Icons.insights),
              label: 'Progress',
            ),
            NavigationDestination(
              icon: Icon(Icons.restaurant_outlined),
              selectedIcon: Icon(Icons.restaurant),
              label: 'Food',
            ),
            NavigationDestination(
              icon: Icon(Icons.monitor_weight_outlined),
              selectedIcon: Icon(Icons.monitor_weight),
              label: 'Body',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
