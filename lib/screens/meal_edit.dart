import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../food/food_ai.dart';
import '../food/meal.dart';
import '../food/my_food.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';

enum MealInput { camera, gallery, text, manual }

/// Starts a new meal: takes/picks the photo first, then opens the editor.
/// Claude is asked only when the user taps Estimate (so a note can be added
/// first and no tokens are spent on a photo that is then discarded).
Future<void> addMeal(
  BuildContext context,
  MealInput input, {
  DateTime? time,
}) async {
  Uint8List? jpeg;
  if (input == MealInput.camera || input == MealInput.gallery) {
    try {
      final x = await ImagePicker().pickImage(
        source: input == MealInput.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        // big enough for Claude to see the food, small enough to be cheap
        maxWidth: 1568,
        maxHeight: 1568,
        imageQuality: 85,
      );
      if (x == null) return;
      jpeg = await x.readAsBytes();
    } catch (e) {
      if (context.mounted)
        toast(context, tr('Could not open the camera: {0}', [e]));
      return;
    }
  }
  if (!context.mounted) return;
  final t = time ?? DateTime.now();
  final meal = Meal(
    id: newId('meal'),
    time: t,
    type: mealTypeFor(t),
    source: switch (input) {
      MealInput.camera || MealInput.gallery => 'photo',
      MealInput.text => 'text',
      MealInput.manual => 'manual',
    },
  );
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => MealEditScreen(meal: meal, isNew: true, newPhoto: jpeg),
    ),
  );
}

Future<void> editMeal(BuildContext context, Meal m) => Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => MealEditScreen(meal: m, isNew: false)),
);

class MealEditScreen extends StatefulWidget {
  const MealEditScreen({
    super.key,
    required this.meal,
    required this.isNew,
    this.newPhoto,
    this.autoEstimate = false,
  });
  final Meal meal;
  final bool isNew;
  final Uint8List? newPhoto;
  final bool autoEstimate;

  @override
  State<MealEditScreen> createState() => _MealEditScreenState();
}

class _MealEditScreenState extends State<MealEditScreen> {
  late Meal m; // working copy
  Uint8List? _photo;
  File? _photoFile;
  bool _busy = false;
  String? _error;

  final _name = TextEditingController();
  final _kcal = TextEditingController();
  final _p = TextEditingController();
  final _f = TextEditingController();
  final _c = TextEditingController();
  final _note = TextEditingController();

  bool get _hasPhoto => _photo != null || _photoFile != null;

  @override
  void initState() {
    super.initState();
    m = Meal.fromJson(widget.meal.toJson());
    _photo = widget.newPhoto;
    _note.text = m.note;
    _fill();
    if (!widget.isNew) {
      AppStore.instance.photoFile(m).then((f) {
        if (mounted) setState(() => _photoFile = f);
      });
    }
    if (widget.autoEstimate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _estimate());
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _kcal, _p, _f, _c, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  String _n(double v, {int digits = 0}) {
    if (v == 0) return '';
    return digits == 0
        ? v.round().toString()
        : fmtKg(double.parse(v.toStringAsFixed(digits)));
  }

  void _fill() {
    _name.text = m.name;
    _kcal.text = _n(m.kcal);
    _p.text = _n(m.protein, digits: 1);
    _f.text = _n(m.fat, digits: 1);
    _c.text = _n(m.carbs, digits: 1);
  }

  double _v(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.').trim()) ?? 0;

  void _read() {
    m.name = _name.text.trim();
    m.kcal = _v(_kcal);
    m.protein = _v(_p);
    m.fat = _v(_f);
    m.carbs = _v(_c);
    m.note = _note.text.trim();
  }

  /// Writes one serving of a saved product into the note for Claude.
  void _addMyFood(MyFood f) {
    final cur = _note.text.trimRight();
    final sep = cur.isEmpty
        ? ''
        : cur.endsWith(',')
        ? ' '
        : ', ';
    setState(() {
      _note.text = '$cur$sep${f.label} ×1';
      _note.selection = TextSelection.collapsed(offset: _note.text.length);
    });
  }

  Future<void> _estimate() async {
    _read();
    if (!_hasPhoto && m.note.isEmpty) {
      setState(() => _error = tr('Describe what you ate first.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final jpeg = _photo ?? await _photoFile?.readAsBytes();
      final e = await FoodAI.instance.estimate(
        modelKey: AppStore.instance.settings.aiModel,
        jpeg: jpeg,
        text: m.note,
        context: foodContext(AppStore.instance),
      );
      if (!mounted) return;
      if (!e.isFood) {
        setState(() {
          _busy = false;
          _error = e.notes.isEmpty
              ? tr('Claude sees no food here. Try another photo.')
              : e.notes;
        });
        return;
      }
      setState(() {
        m.name = e.dish;
        m.items = e.items;
        m.kcal = e.kcal;
        m.protein = e.protein;
        m.fat = e.fat;
        m.carbs = e.carbs;
        m.model = e.model;
        m.confidence = e.confidence;
        m.aiNote = e.notes;
        if (m.source == 'manual') m.source = jpeg != null ? 'photo' : 'text';
        _fill();
        _busy = false;
      });
    } on FoodAIException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e';
        });
      }
    }
  }

  void _scale(double f) {
    _read();
    setState(() {
      m.kcal *= f;
      m.protein *= f;
      m.fat *= f;
      m.carbs *= f;
      m.items = m.items.map((e) => e.scaled(f)).toList();
      _fill();
    });
  }

  Future<void> _pickTime() async {
    final d = await showDatePicker(
      context: context,
      initialDate: m.time,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(m.time),
    );
    if (t == null) return;
    setState(() => m.time = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    _read();
    if (m.kcal <= 0 && m.name.isEmpty) {
      toast(context, tr('Enter at least the calories'));
      return;
    }
    final st = AppStore.instance;
    if (_photo != null) {
      try {
        final dir = await st.photoDir();
        final name = '${m.id}.jpg';
        await File('${dir.path}/$name').writeAsBytes(_photo!, flush: true);
        m.photo = name;
        m.photoDrive = null;
      } catch (e) {
        if (mounted) toast(context, tr('Could not save the photo: {0}', [e]));
      }
    }
    st.upsertMeal(m);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final go = await confirm(
      context,
      tr('Delete this meal?'),
      tr(
        'It is removed from the log. A photo already in Google Drive stays there.',
      ),
      ok: tr('Delete'),
      danger: true,
    );
    if (!go) return;
    await AppStore.instance.deleteMeal(m.id);
    if (mounted) Navigator.pop(context);
  }

  Widget _spinner() => const SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );

  @override
  Widget build(BuildContext context) {
    final textOnly = !_hasPhoto;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? tr('NEW MEAL') : tr('MEAL')),
        actions: [
          if (!widget.isNew)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
        children: [
          if (_hasPhoto)
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: _photo != null
                    ? Image.memory(_photo!, fit: BoxFit.cover)
                    : Image.file(_photoFile!, fit: BoxFit.cover),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            minLines: textOnly ? 2 : 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: textOnly
                  ? tr('What did you eat?')
                  : tr('Note for Claude (optional)'),
              hintText: textOnly
                  ? tr('e.g. buckwheat 200 g, 2 eggs, chicken breast 150 g')
                  : tr('e.g. rice ~250 g, cooked in 1 tbsp oil'),
            ),
          ),
          if (AppStore.instance.myFoods.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final f in AppStore.instance.myFoods)
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 16),
                      label: Text(f.label),
                      onPressed: () => _addMyFood(f),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          if (m.source != 'manual' || textOnly) ...[
            if (m.model == null)
              // First estimate: the main action of the screen. Nothing is
              // sent to Claude until this is tapped.
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _estimate,
                  icon: _busy ? _spinner() : const Icon(Icons.auto_awesome),
                  label: Text(
                    _busy
                        ? tr('Claude is estimating…')
                        : tr('Estimate with Claude'),
                  ),
                ),
              )
            else
              OutlinedButton.icon(
                onPressed: _busy ? null : _estimate,
                icon: _busy ? _spinner() : const Icon(Icons.auto_awesome),
                label: Text(
                  _busy ? tr('Claude is estimating…') : tr('Re-estimate'),
                ),
              ),
            if (m.model == null && !_busy && _hasPhoto) ...[
              const SizedBox(height: 6),
              Text(
                tr(
                  'Add a note if you like, then tap Estimate. Nothing is sent before that.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: C.text3, fontSize: 12),
              ),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: C.redDim,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(_error!),
            ),
          ],
          if (m.model != null && !_busy) ...[
            const SizedBox(height: 12),
            _AiInfo(meal: m),
          ],
          SectionTitle(tr('Meal')),
          Wrap(
            spacing: 8,
            children: [
              for (final t in MealType.values)
                ChoiceChip(
                  label: Text(mealLabel(t)),
                  selected: m.type == t,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => m.type = t),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: Text(df('EEE d MMM, HH:mm').format(m.time)),
            trailing: const Icon(Icons.edit_outlined, size: 18),
            onTap: _pickTime,
          ),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: tr('Dish')),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(flex: 4, child: _num(_kcal, tr('kcal'), decimal: false)),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: _num(_p, tr('Protein g'))),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: _num(_f, tr('Fat g'))),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: _num(_c, tr('Carbs g'))),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 6),
            child: Text(
              tr('Ate more or less? Scale the portion:'),
              style: TextStyle(color: C.text3, fontSize: 12),
            ),
          ),
          Row(
            children: [
              for (final (l, f) in const [
                ('×½', 0.5),
                ('×¾', 0.75),
                ('×1¼', 1.25),
                ('×1½', 1.5),
                ('×2', 2.0),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: () => _scale(f),
                      child: Text(l),
                    ),
                  ),
                ),
            ],
          ),
          if (m.items.isNotEmpty) ...[
            SectionTitle(tr('What Claude sees')),
            Material(
              color: C.card,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final it in m.items)
                    ListTile(
                      dense: true,
                      title: Text(it.name),
                      subtitle: Text(
                        '${it.grams.round()} ${tr('g')} · ${tr('P {0} · F {1} · C {2}', [it.protein.toStringAsFixed(1), it.fat.toStringAsFixed(1), it.carbs.toStringAsFixed(1)])}',
                        style: const TextStyle(color: C.text3),
                      ),
                      trailing: Text('${it.kcal.round()}', style: disp(22)),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(tr('SAVE')),
          ),
        ),
      ),
    );
  }

  Widget _num(TextEditingController c, String label, {bool decimal = true}) =>
      TextField(
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            RegExp(decimal ? r'[0-9.,]' : r'[0-9]'),
          ),
        ],
        textAlign: TextAlign.center,
        style: disp(26),
        decoration: InputDecoration(
          labelText: label,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 14,
          ),
        ),
      );
}

class _AiInfo extends StatelessWidget {
  const _AiInfo({required this.meal});
  final Meal meal;

  @override
  Widget build(BuildContext context) {
    final conf = meal.confidence ?? '';
    final color = switch (conf) {
      'high' => C.green,
      'low' => C.redHi,
      _ => C.text2,
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, size: 16, color: C.text2),
              const SizedBox(width: 6),
              Text(
                tr('Claude estimate'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              if (conf.isNotEmpty)
                Text(
                  tr('{0} CONFIDENCE', [tr(conf).toUpperCase()]),
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
            ],
          ),
          if (meal.aiNote.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(meal.aiNote, style: const TextStyle(color: C.text2)),
          ],
        ],
      ),
    );
  }
}
