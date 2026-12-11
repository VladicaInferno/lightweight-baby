import 'package:material_ui/material_ui.dart';

import '../cloud/drive_backup.dart';
import '../health/health_sync.dart';
import '../l10n.dart';
import '../models.dart';
import '../notifications.dart';
import '../seed.dart';
import '../store.dart';
import '../theme.dart';
import '../screens/body_weight.dart';
import '../screens/food_setup.dart';
import '../screens/plans.dart';
import '../screens/settings.dart';

/// How the new user wants to start.
enum StartChoice { sample, empty, restore }

/// First-run welcome: language, how the app works, starting plan and the
/// optional extras. Shown once (settings.onboarded); can be replayed from
/// Settings. [onDone] is called when the user finishes or skips.
class WelcomeFlow extends StatefulWidget {
  final VoidCallback onDone;
  final bool replay;
  const WelcomeFlow({super.key, required this.onDone, this.replay = false});

  @override
  State<WelcomeFlow> createState() => _WelcomeFlowState();
}

class _WelcomeFlowState extends State<WelcomeFlow> {
  final _pc = PageController();
  int _page = 0;
  StartChoice _choice = StartChoice.sample;
  bool _restored = false;
  static const _pages = 4;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _go(int p) => _pc.animateToPage(
    p,
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
  );

  Future<void> _next() async {
    if (_page == 2 && !widget.replay) {
      if (_choice == StartChoice.restore && !_restored) {
        final ok = await importBackup(context);
        if (!mounted) return;
        if (!ok) return;
        setState(() => _restored = true);
      }
    }
    if (_page < _pages - 1) {
      _go(_page + 1);
    } else {
      await _finish();
    }
  }

  /// Applies the plan choice. Only on the real first run: a replay from
  /// Settings never touches the user's plans.
  void _applyChoice() {
    if (widget.replay) return;
    final st = AppStore.instance;
    switch (_choice) {
      case StartChoice.sample:
        // A fresh install already has the sample plan; put it back if the
        // user removed it some other way.
        if (st.plans.isEmpty) {
          final p = buildSeedPlan();
          st.plans = [p];
          st.settings.activePlanId = p.id;
        }
      case StartChoice.empty:
        final p = Plan(
          id: newId('plan'),
          name: tr('My plan'),
          days: [PlanDay(id: newId('day'), name: tr('Day A'))],
        );
        st.plans = [...st.plans.where((x) => x.id != 'plan_fullbody_abc'), p];
        st.settings.activePlanId = p.id;
      case StartChoice.restore:
        break;
    }
  }

  Future<void> _finish({bool openSettings = false}) async {
    final st = AppStore.instance;
    _applyChoice();
    st.settings.onboarded = true;
    st.changed();
    final openPlan = !widget.replay && _choice == StartChoice.empty;
    widget.onDone();
    // let the home screen appear first
    await Future<void>.delayed(const Duration(milliseconds: 350));
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    if (openPlan && st.activePlan != null) {
      nav.push(
        MaterialPageRoute(
          builder: (_) => PlanEditScreen(plan: st.activePlan!.deepCopy()),
        ),
      );
    } else if (openSettings) {
      nav.push(MaterialPageRoute(builder: (_) => const _SettingsPage()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages - 1;
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
              child: Row(
                children: [
                  for (var i = 0; i < _pages; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _page ? 26 : 10,
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= _page ? C.red : C.line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  const Spacer(),
                  if (!last)
                    TextButton(
                      onPressed: () => _finish(),
                      child: Text(
                        tr('Skip'),
                        style: const TextStyle(color: C.text2),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pc,
                onPageChanged: (p) => setState(() => _page = p),
                children: [
                  _HelloPage(onLang: () => setState(() {})),
                  const _HowPage(),
                  _PlanPage(
                    choice: _choice,
                    replay: widget.replay,
                    restored: _restored,
                    onChoice: (c) => setState(() => _choice = c),
                  ),
                  const _ExtrasPage(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Row(
                children: [
                  if (_page > 0)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: SizedBox(
                        height: 56,
                        child: OutlinedButton(
                          onPressed: () => _go(_page - 1),
                          child: const Icon(Icons.arrow_back),
                        ),
                      ),
                    ),
                  Expanded(
                    child: SizedBox(
                      height: 56,
                      child: FilledButton(
                        onPressed: _next,
                        child: Text(
                          last
                              ? tr("LET'S GO")
                              : (_page == 2 &&
                                        _choice == StartChoice.restore &&
                                        !_restored &&
                                        !widget.replay
                                    ? tr('CHOOSE BACKUP FILE')
                                    : tr('NEXT')),
                          style: disp(24, spacing: 1.5),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (last)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextButton(
                  onPressed: () => _finish(openSettings: true),
                  child: Text(tr('Finish and open Settings')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Settings as a pushed page (the tab version has no back button).
class _SettingsPage extends StatelessWidget {
  const _SettingsPage();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppStore.instance,
    builder: (_, _) => const SettingsScreen(),
  );
}

/// Root navigator, so the welcome flow can open screens after it closes.
final navigatorKey = GlobalKey<NavigatorState>();

// ------------------------------------------------------------------ pages

class _PageBody extends StatelessWidget {
  final List<Widget> children;
  const _PageBody({required this.children});
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
    children: children,
  );
}

class _HelloPage extends StatelessWidget {
  final VoidCallback onLang;
  const _HelloPage({required this.onLang});
  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    return _PageBody(
      children: [
        const SizedBox(height: 24),
        Center(child: Image.asset('assets/logo_mark.png', width: 132)),
        const SizedBox(height: 24),
        Center(child: Text('LIGHTWEIGHT', style: disp(48, spacing: 4))),
        Center(
          child: Text('BABY!', style: disp(48, color: C.red, spacing: 4)),
        ),
        const SizedBox(height: 20),
        Text(
          tr(
            'Your strength log: plans, working weights, body weight and food. Everything stays on your phone, no account needed.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: C.text2, fontSize: 16, height: 1.4),
        ),
        const SizedBox(height: 32),
        Center(
          child: Text(
            tr('Language').toUpperCase(),
            style: disp(18, color: C.text3, spacing: 2),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          children: [
            for (final e in appLanguages.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: st.settings.language == e.key,
                onSelected: (_) {
                  st.settings.language = e.key;
                  st.changed();
                  if (st.settings.reminderOn) {
                    Reminders.schedule(
                      st.settings.reminderHour,
                      st.settings.reminderMinute,
                    ).catchError((_) {});
                  }
                  onLang();
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const _Point(this.icon, this.title, this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: C.redDim,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: C.red),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title.toUpperCase(), style: disp(21, spacing: 1.2)),
              const SizedBox(height: 4),
              Text(
                text,
                style: const TextStyle(
                  color: C.text2,
                  fontSize: 14.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _HowPage extends StatelessWidget {
  const _HowPage();
  @override
  Widget build(BuildContext context) => _PageBody(
    children: [
      Text(tr('HOW IT WORKS'), style: disp(40, spacing: 2)),
      const SizedBox(height: 22),
      _Point(
        Icons.view_week_rounded,
        tr('Plan with days A, B, C'),
        tr(
          'Any number of days. The app always offers the next day in order, A → B → C → A, whatever weekday it is.',
        ),
      ),
      _Point(
        Icons.fitness_center,
        tr('One working set'),
        tr(
          'For each exercise you log the weight and reps of your working set. Two warm-up sets are suggested as a hint.',
        ),
      ),
      _Point(
        Icons.trending_up,
        tr('Beat last time'),
        tr(
          'Next session shows your previous result. Add weight with +2 / +2.5 / +5 kg and adjust reps with the arrows.',
        ),
      ),
      _Point(
        Icons.monitor_weight_outlined,
        tr('Body weight and food'),
        tr(
          'Log your weight daily and see the 7-day average. Snap a meal photo to estimate calories (needs your own Claude API key).',
        ),
      ),
    ],
  );
}

class _PlanPage extends StatelessWidget {
  final StartChoice choice;
  final bool replay;
  final bool restored;
  final ValueChanged<StartChoice> onChoice;
  const _PlanPage({
    required this.choice,
    required this.replay,
    required this.restored,
    required this.onChoice,
  });

  @override
  Widget build(BuildContext context) {
    if (replay) {
      return _PageBody(
        children: [
          Text(tr('YOUR PLAN'), style: disp(40, spacing: 2)),
          const SizedBox(height: 16),
          Text(
            tr(
              'Manage plans from the list icon on the Train tab or in Settings → Plans. Edit days, add exercises from the library, set the starting weight and reps.',
            ),
            style: const TextStyle(color: C.text2, fontSize: 15, height: 1.4),
          ),
        ],
      );
    }
    Widget opt(StartChoice c, IconData icon, String title, String text) {
      final sel = c == choice;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: sel ? C.redDim : C.card,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => onChoice(c),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: sel ? C.red : C.line),
              ),
              child: Row(
                children: [
                  Icon(icon, color: sel ? C.red : C.text2, size: 30),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title.toUpperCase(), style: disp(21, spacing: 1)),
                        const SizedBox(height: 4),
                        Text(
                          text,
                          style: const TextStyle(
                            color: C.text2,
                            fontSize: 13.5,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    sel ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: sel ? C.red : C.text3,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return _PageBody(
      children: [
        Text(tr('HOW DO YOU START?'), style: disp(40, spacing: 2)),
        const SizedBox(height: 18),
        opt(
          StartChoice.sample,
          Icons.auto_awesome_outlined,
          tr('Sample plan'),
          tr(
            'Full body A/B/C, 3 days, ~11 exercises each. Weights are empty: your first workout sets them. Edit anything later.',
          ),
        ),
        opt(
          StartChoice.empty,
          Icons.edit_note_rounded,
          tr('Build my own'),
          tr('Start with an empty plan and pick exercises from the library.'),
        ),
        opt(
          StartChoice.restore,
          Icons.restore_rounded,
          tr('Restore a backup'),
          restored
              ? tr('Backup imported.')
              : tr(
                  'Moving from another phone? Pick a Lightweight Baby CSV backup.',
                ),
        ),
      ],
    );
  }
}

class _ExtrasPage extends StatelessWidget {
  const _ExtrasPage();
  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    final s = st.settings;
    Widget tile(
      IconData icon,
      String title,
      String text, {
      String? action,
      VoidCallback? onTap,
      bool done = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        decoration: BoxDecoration(
          color: C.card,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, color: C.red),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    text,
                    style: const TextStyle(
                      color: C.text3,
                      fontSize: 12.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            if (done)
              const Padding(
                padding: EdgeInsets.all(10),
                child: Icon(Icons.check_circle, color: C.green),
              )
            else if (action != null)
              TextButton(onPressed: onTap, child: Text(action)),
          ],
        ),
      ),
    );

    return ListenableBuilder(
      listenable: st,
      builder: (context, _) => _PageBody(
        children: [
          Text(tr('OPTIONAL EXTRAS'), style: disp(40, spacing: 2)),
          const SizedBox(height: 8),
          Text(
            tr('All of these can be set up now or later in Settings.'),
            style: const TextStyle(color: C.text2, fontSize: 14),
          ),
          const SizedBox(height: 16),
          tile(
            Icons.monitor_weight_outlined,
            tr('Today\'s body weight'),
            tr('Starts your weight chart.'),
            action: tr('Log'),
            done: st.bodyWeights.any(
              (b) => dateOnly(b.date) == dateOnly(DateTime.now()),
            ),
            onTap: () => logBodyWeight(context),
          ),
          tile(
            Icons.alarm,
            tr('Daily weigh-in reminder'),
            tr('A notification every morning at the time you choose.'),
            action: tr('Set'),
            done: s.reminderOn,
            onTap: () => setupReminder(context),
          ),
          tile(
            Icons.person_outline,
            tr('Food profile'),
            tr('Height, age and goal for your daily calorie target.'),
            action: tr('Fill in'),
            done: s.heightCm > 0 && s.birthYear > 0 && s.sex.isNotEmpty,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NutritionProfileScreen()),
            ),
          ),
          tile(
            Icons.watch_outlined,
            tr('Smartwatch workouts'),
            tr(
              'Settings → Smartwatch: reads calories and heart rate from {0}.',
              [HealthSync.healthName],
            ),
          ),
          if (DriveBackup.available)
            tile(
              Icons.cloud_upload_outlined,
              tr('Google Drive backup'),
              tr(
                'Settings → Google Drive: automatic backup to your own Drive.',
              ),
            ),
          tile(
            Icons.photo_camera_outlined,
            tr('Meal photo calories'),
            tr(
              'Settings → Food AI: paste your own Anthropic API key (about \$0.001 per photo).',
            ),
          ),
        ],
      ),
    );
  }
}
