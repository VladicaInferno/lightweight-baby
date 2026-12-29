import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../food/food_ai.dart';
import '../food/my_food.dart';
import '../l10n.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

Future<void> openMyFoods(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => const MyFoodsScreen()),
);

/// Products the user eats often and a standing note; both go to Claude with
/// every estimate.
class MyFoodsScreen extends StatefulWidget {
  const MyFoodsScreen({super.key});
  @override
  State<MyFoodsScreen> createState() => _MyFoodsScreenState();
}

class _MyFoodsScreenState extends State<MyFoodsScreen> {
  final st = AppStore.instance;
  late final _note = TextEditingController(text: st.settings.foodNote);

  @override
  void dispose() {
    // typed text counts even when the user just goes back
    final v = _note.text.trim();
    if (v != st.settings.foodNote) {
      st.settings.foodNote = v;
      WidgetsBinding.instance.addPostFrameCallback((_) => st.changed());
    }
    _note.dispose();
    super.dispose();
  }

  void _edit(MyFood? f) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => MyFoodEditScreen(food: f)),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: st,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(tr('MY PRODUCTS'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Text(
            tr(
              'Add what you eat often once. Then write just "protein" or "2 scoops of protein" in a meal: Claude takes the values from here.',
            ),
            style: const TextStyle(color: C.text2, height: 1.4),
          ),
          const SizedBox(height: 14),
          if (st.myFoods.isNotEmpty)
            Material(
              color: C.card,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final f in st.myFoods)
                    ListTile(
                      title: Text(f.label),
                      subtitle: Text(
                        [
                          if (f.nickname.isNotEmpty) f.name,
                          tr('P {0} · F {1} · C {2}', [
                            f.protein.toStringAsFixed(1),
                            f.fat.toStringAsFixed(1),
                            f.carbs.toStringAsFixed(1),
                          ]),
                        ].join('\n'),
                        style: const TextStyle(color: C.text3),
                      ),
                      trailing: Text('${f.kcal.round()}', style: disp(24)),
                      onTap: () => _edit(f),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _edit(null),
            icon: const Icon(Icons.add),
            label: Text(tr('Add product')),
          ),
          SectionTitle(tr('Note for Claude')),
          TextField(
            controller: _note,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: tr(
                'e.g. I cook without oil. I weigh rice and buckwheat dry. Milk is always 1.5 %.',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              tr('Sent with every meal estimate, together with the products.'),
              style: const TextStyle(color: C.text3, fontSize: 12),
            ),
          ),
        ],
      ),
    ),
  );
}

class MyFoodEditScreen extends StatefulWidget {
  const MyFoodEditScreen({super.key, this.food});
  final MyFood? food;
  @override
  State<MyFoodEditScreen> createState() => _MyFoodEditScreenState();
}

class _MyFoodEditScreenState extends State<MyFoodEditScreen> {
  late final f = widget.food;
  late final _name = TextEditingController(text: f?.name);
  late final _nick = TextEditingController(text: f?.nickname);
  late final _serving = TextEditingController(text: f?.serving);
  late final _g = _num(f?.servingG);
  late final _kcal = _num(f?.kcal);
  late final _p = _num(f?.protein);
  late final _f = _num(f?.fat);
  late final _c = _num(f?.carbs);
  late String _source = f?.sourceUrl ?? '';
  String _notes = '';
  String? _error;
  bool _busy = false;

  static String _txt(double? v) => v == null || v == 0 ? '' : fmtKg(v);
  static TextEditingController _num(double? v) =>
      TextEditingController(text: _txt(v));

  double _v(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.').trim()) ?? 0;

  @override
  void dispose() {
    for (final c in [_name, _nick, _serving, _g, _kcal, _p, _f, _c]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _lookup() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = tr('Type the brand and product first.'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await FoodAI.instance.lookupProduct(
        _name.text,
        modelKey: AppStore.instance.settings.aiModel,
      );
      if (!mounted) return;
      setState(() {
        if (r.name.isNotEmpty) _name.text = r.name;
        _serving.text = r.serving;
        _g.text = _txt(r.servingG);
        _kcal.text = _txt(r.kcal);
        _p.text = _txt(r.protein);
        _f.text = _txt(r.fat);
        _c.text = _txt(r.carbs);
        _source = r.sourceUrl;
        _notes = r.notes;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty || _v(_kcal) <= 0) {
      setState(() => _error = tr('Enter the name and calories per serving.'));
      return;
    }
    AppStore.instance.upsertMyFood(
      MyFood(
        id: f?.id ?? newId('food'),
        name: name,
        nickname: _nick.text.trim(),
        serving: _serving.text.trim(),
        servingG: _v(_g),
        kcal: _v(_kcal),
        protein: _v(_p),
        fat: _v(_f),
        carbs: _v(_c),
        sourceUrl: _source,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final go = await confirm(
      context,
      tr('Delete this product?'),
      tr('Meals already logged stay as they are.'),
      ok: tr('Delete'),
      danger: true,
    );
    if (!go || !mounted) return;
    AppStore.instance.deleteMyFood(f!.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(f == null ? tr('NEW PRODUCT') : tr('PRODUCT')),
      actions: [
        if (f != null)
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: tr('Brand, product, flavour'),
            hintText: 'Optimum Nutrition Platinum Hydrowhey, chocolate',
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 52,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _lookup,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.travel_explore),
            label: Text(
              _busy ? tr('Searching the web…') : tr('Find values online'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
          child: Text(
            tr(
              'Claude searches the web with your API key, a few cents per search. Only once per product.',
            ),
            style: const TextStyle(color: C.text3, fontSize: 12),
          ),
        ),
        if (_error != null)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: C.redDim,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(_error!),
          ),
        if (_source.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: C.card,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Compare with the label on your pack before saving.'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (_notes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(_notes, style: const TextStyle(color: C.text2)),
                ],
                const SizedBox(height: 4),
                SelectableText(
                  _source,
                  style: const TextStyle(color: C.text3, fontSize: 12),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        TextField(
          controller: _nick,
          decoration: InputDecoration(
            labelText: tr('What you call it'),
            hintText: tr('e.g. protein'),
          ),
        ),
        SectionTitle(tr('Per serving')),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: _serving,
                decoration: InputDecoration(
                  labelText: tr('Serving'),
                  hintText: tr('e.g. 1 scoop'),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: _field(_g, tr('g'))),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(flex: 4, child: _field(_kcal, tr('kcal'))),
            const SizedBox(width: 8),
            Expanded(flex: 3, child: _field(_p, tr('Protein g'))),
            const SizedBox(width: 8),
            Expanded(flex: 3, child: _field(_f, tr('Fat g'))),
            const SizedBox(width: 8),
            Expanded(flex: 3, child: _field(_c, tr('Carbs g'))),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _busy ? null : _save, child: Text(tr('SAVE'))),
      ],
    ),
  );

  Widget _field(TextEditingController c, String label) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
    textAlign: TextAlign.center,
    style: disp(26),
    decoration: InputDecoration(
      labelText: label,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
    ),
  );
}
