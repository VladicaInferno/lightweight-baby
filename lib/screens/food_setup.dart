import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../food/food_ai.dart';
import 'my_foods.dart';
import '../food/nutrition.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import '../health/health_sync.dart';
import '../l10n.dart';

/// Asks for the Claude API key. Returns true when a working key is saved.
Future<bool> editApiKey(BuildContext context) async {
  final ai = FoodAI.instance;
  final cur = await ai.key();
  if (!context.mounted) return false;
  final ctl = TextEditingController();
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      String? err;
      var busy = false;
      return StatefulBuilder(
        builder: (ctx, set) {
          Future<void> save() async {
            final k = ctl.text.trim();
            if (k.isEmpty) return;
            set(() {
              busy = true;
              err = null;
            });
            final e = await ai.testKey(k);
            if (e != null && !e.startsWith(tr('No internet'))) {
              set(() {
                busy = false;
                err = e;
              });
              return;
            }
            await ai.setKey(k);
            if (ctx.mounted) Navigator.pop(ctx, true);
          }

          return AlertDialog(
            title: Text(tr('Claude API key')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(
                    'Create a key at console.anthropic.com → API keys, then paste it here. '
                    'It is stored encrypted on this phone only (never in backups or Drive).',
                  ),
                  style: TextStyle(color: C.text2),
                ),
                if (cur != null && cur.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    tr('Current: {0}', [FoodAI.mask(cur)]),
                    style: const TextStyle(color: C.text3),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: ctl,
                  autofocus: true,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(hintText: 'sk-ant-…'),
                  onSubmitted: (_) => save(),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () async {
                      final d = await Clipboard.getData('text/plain');
                      if (d?.text != null) ctl.text = d!.text!.trim();
                    },
                    icon: const Icon(Icons.content_paste, size: 18),
                    label: Text(tr('Paste')),
                  ),
                ),
                if (err != null)
                  Text(err!, style: const TextStyle(color: C.redHi)),
              ],
            ),
            actions: [
              if (cur != null && cur.isNotEmpty)
                TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          await ai.setKey(null);
                          if (ctx.mounted) Navigator.pop(ctx, false);
                        },
                  child: Text(tr('Remove'), style: TextStyle(color: C.text2)),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('Cancel'), style: TextStyle(color: C.text2)),
              ),
              FilledButton(
                onPressed: busy ? null : save,
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(tr('Save')),
              ),
            ],
          );
        },
      );
    },
  );
  return r ?? false;
}

Future<void> editNutritionProfile(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => const NutritionProfileScreen()),
);

class NutritionProfileScreen extends StatefulWidget {
  const NutritionProfileScreen({super.key});
  @override
  State<NutritionProfileScreen> createState() => _NutritionProfileState();
}

class _NutritionProfileState extends State<NutritionProfileScreen> {
  final st = AppStore.instance;

  void _set(void Function() f) {
    f();
    st.changed();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final s = st.settings;
        final n = Nutrition(st);
        final w = n.weightOn(DateTime.now());
        final bmr = n.bmrOn(DateTime.now());
        final burn = n.expectedBurn();
        final target = n.target();
        return Scaffold(
          appBar: AppBar(title: Text(tr('PROFILE & GOAL'))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              SectionTitle(tr('You')),
              Row(
                children: [
                  for (final (k, l) in [
                    ('male', tr('Male')),
                    ('female', tr('Female')),
                  ]) ...[
                    Expanded(
                      child: ChoiceChip(
                        label: SizedBox(
                          width: double.infinity,
                          child: Text(l, textAlign: TextAlign.center),
                        ),
                        selected: s.sex == k,
                        showCheckmark: false,
                        onSelected: (_) => _set(() => s.sex = k),
                      ),
                    ),
                    if (k == 'male') const SizedBox(width: 8),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              _group([
                ListTile(
                  leading: const Icon(Icons.cake_outlined),
                  title: Text(tr('Year of birth')),
                  trailing: Text(
                    s.birthYear > 0 ? '${s.birthYear}' : tr('Set'),
                    style: disp(24, color: C.red),
                  ),
                  onTap: () async {
                    final v = await askNumber(
                      context,
                      title: tr('Year of birth'),
                      initial: s.birthYear > 0 ? s.birthYear.toDouble() : null,
                      decimal: false,
                    );
                    if (v != null && v > 1920 && v < DateTime.now().year) {
                      _set(() => s.birthYear = v.round());
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.height),
                  title: Text(tr('Height')),
                  trailing: Text(
                    s.heightCm > 0 ? '${s.heightCm} ${tr('cm')}' : tr('Set'),
                    style: disp(24, color: C.red),
                  ),
                  onTap: () async {
                    final v = await askNumber(
                      context,
                      title: tr('Height'),
                      unit: tr('cm'),
                      initial: s.heightCm > 0 ? s.heightCm.toDouble() : null,
                      decimal: false,
                    );
                    if (v != null && v > 100 && v < 250) {
                      _set(() => s.heightCm = v.round());
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.monitor_weight_outlined),
                  title: Text(tr('Body weight')),
                  subtitle: Text(
                    tr('7-day average from the Body tab'),
                    style: TextStyle(color: C.text3),
                  ),
                  trailing: Text(
                    w == null
                        ? tr('Log in Body')
                        : '${w.toStringAsFixed(1)} ${tr('kg')}',
                    style: disp(24, color: C.text2),
                  ),
                ),
              ]),
              SectionTitle(tr('Daily activity')),
              Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(
                  tr(
                    'Used only when there is no watch data in {0}. '
                    'With the watch the app counts resting energy + active calories it measured.',
                    [HealthSync.healthName],
                  ),
                  style: TextStyle(color: C.text3, fontSize: 12),
                ),
              ),
              _group([
                for (final e in activityLevels.entries)
                  ListTile(
                    leading: Icon(
                      s.activity == e.key
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: s.activity == e.key ? C.red : C.text3,
                    ),
                    title: Text('${tr(e.value.$2)}  ×${e.value.$1}'),
                    subtitle: Text(
                      tr(e.value.$3),
                      style: const TextStyle(color: C.text3),
                    ),
                    onTap: () => _set(() => s.activity = e.key),
                  ),
              ]),
              SectionTitle(tr('Goal')),
              Row(
                children: [
                  for (final (k, l) in [
                    ('cut', tr('Cut')),
                    ('maintain', tr('Maintain')),
                    ('bulk', tr('Bulk')),
                  ]) ...[
                    Expanded(
                      child: ChoiceChip(
                        label: SizedBox(
                          width: double.infinity,
                          child: Text(l, textAlign: TextAlign.center),
                        ),
                        selected: s.goal == k,
                        showCheckmark: false,
                        onSelected: (_) => _set(() {
                          s.goal = k;
                          s.goalRateG = k == 'bulk' ? 250 : 500;
                        }),
                      ),
                    ),
                    if (k != 'bulk') const SizedBox(width: 8),
                  ],
                ],
              ),
              if (s.goal != 'maintain') ...[
                const SizedBox(height: 12),
                Text(
                  tr(
                    s.goal == 'cut'
                        ? 'Lose {0} kg per week ({1} kcal/day deficit)'
                        : 'Gain {0} kg per week ({1} kcal/day surplus)',
                    [
                      (s.goalRateG / 1000).toStringAsFixed(2),
                      (s.goalRateG / 1000 * kcalPerKg / 7).round(),
                    ],
                  ),
                  style: const TextStyle(color: C.text2),
                ),
                Slider(
                  value: s.goalRateG.toDouble().clamp(100, 1000),
                  min: 100,
                  max: 1000,
                  divisions: 18,
                  onChanged: (v) => _set(() => s.goalRateG = v.round()),
                ),
                Text(
                  s.goal == 'cut'
                      ? tr(
                          'Keeping muscle: 0.3–0.7 kg/wk (about 0.5–1 % of body weight).',
                        )
                      : tr('Lean bulk: 0.2–0.4 kg/wk.'),
                  style: const TextStyle(color: C.text3, fontSize: 12),
                ),
              ],
              SectionTitle(tr('Your numbers')),
              _group([
                ListTile(
                  title: Text(tr('Resting energy (BMR)')),
                  subtitle: Text(
                    tr('Mifflin-St Jeor: what the body burns doing nothing'),
                    style: TextStyle(color: C.text3),
                  ),
                  trailing: Text(
                    bmr == null ? '–' : '${bmr.round()}',
                    style: disp(24),
                  ),
                ),
                ListTile(
                  title: Text(tr('Burned per day')),
                  subtitle: Text(
                    tr('Watch average of the last week, or BMR × activity'),
                    style: TextStyle(color: C.text3),
                  ),
                  trailing: Text(
                    burn == null ? '–' : '${burn.round()}',
                    style: disp(24),
                  ),
                ),
                ListTile(
                  title: Text(tr('Daily target')),
                  subtitle: Text(
                    s.kcalTarget > 0
                        ? tr('Set by hand. Tap to change or clear.')
                        : tr('Automatic. Tap to set your own.'),
                    style: const TextStyle(color: C.text3),
                  ),
                  trailing: Text(
                    target == null ? '–' : '${target.round()}',
                    style: disp(24, color: C.red),
                  ),
                  onTap: () async {
                    final v = await askNumber(
                      context,
                      title: tr('Daily target (0 = automatic)'),
                      unit: tr('kcal'),
                      initial: s.kcalTarget > 0
                          ? s.kcalTarget.toDouble()
                          : target?.roundToDouble(),
                      decimal: false,
                    );
                    if (v != null) _set(() => s.kcalTarget = v.round());
                  },
                ),
                ListTile(
                  title: Text(tr('Protein target')),
                  subtitle: Text(
                    tr('2 g per kg of body weight'),
                    style: TextStyle(color: C.text3),
                  ),
                  trailing: Text(
                    n.proteinTarget() == null
                        ? '–'
                        : '${n.proteinTarget()!.round()} ${tr('g')}',
                    style: disp(24),
                  ),
                ),
              ]),
            ],
          ),
        );
      },
    );
  }

  Widget _group(List<Widget> children) => Material(
    color: C.card,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}

/// Settings card: API key + model.
class FoodAiCard extends StatelessWidget {
  const FoodAiCard({super.key});

  @override
  Widget build(BuildContext context) {
    final ai = FoodAI.instance;
    ai.key();
    // Listens to the store too: the card is const inside Settings, so a
    // parent rebuild skips it and a model change would not show.
    return ListenableBuilder(
      listenable: Listenable.merge([ai.hasKeyNotifier, AppStore.instance]),
      builder: (context, _) {
        final has = ai.hasKeyNotifier.value;
        final s = AppStore.instance.settings;
        return Material(
          color: C.card,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: Icon(
                  has ? Icons.key : Icons.key_off_outlined,
                  color: has ? null : C.red,
                ),
                title: Text(tr('Claude API key')),
                subtitle: Text(
                  has
                      ? tr('Saved on this phone (encrypted)')
                      : tr('Needed for calories from photos'),
                  style: const TextStyle(color: C.text3),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final ok = await editApiKey(context);
                  if (ok && context.mounted)
                    toast(context, tr('Key works. Saved'));
                },
              ),
              if (has)
                ListTile(
                  leading: const Icon(Icons.wifi_tethering),
                  title: Text(tr('Test the key')),
                  onTap: () async {
                    final err = await ai.testKey();
                    if (context.mounted) toast(context, err ?? tr('Key works'));
                  },
                ),
              const Divider(),
              for (final e in FoodAI.models.entries)
                ListTile(
                  leading: Icon(
                    s.aiModel == e.key
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: s.aiModel == e.key ? C.red : C.text3,
                  ),
                  title: Text(e.value.$2),
                  subtitle: Text(
                    tr(e.value.$3),
                    style: const TextStyle(color: C.text3),
                  ),
                  onTap: () {
                    s.aiModel = e.key;
                    AppStore.instance.changed();
                  },
                ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.shopping_basket_outlined),
                title: Text(tr('My products & notes for Claude')),
                subtitle: Text(
                  AppStore.instance.myFoods.isEmpty
                      ? tr('Protein, yogurt… what you eat often')
                      : AppStore.instance.myFoods
                            .map((f) => f.label)
                            .join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.text3),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openMyFoods(context),
              ),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(tr('Nutrition profile & goal')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => editNutritionProfile(context),
              ),
            ],
          ),
        );
      },
    );
  }
}
