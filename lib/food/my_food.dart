import '../store.dart';

double _n(dynamic v) => v is num ? v.toDouble() : 0;

/// "24" / "1.5"
String _s(double v) => v == v.roundToDouble()
    ? v.toStringAsFixed(0)
    : v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

/// A product the user eats often, with the values of its label. Sent along
/// with every estimate, so "a scoop of protein" means exactly this one.
class MyFood {
  final String id;
  String name; // brand, product, flavour
  String nickname; // what the user calls it, e.g. "protein"
  String serving; // e.g. "1 scoop"
  double servingG; // 0 = unknown
  // per serving
  double kcal;
  double protein;
  double fat;
  double carbs;
  String sourceUrl; // page the values came from, '' = typed in

  MyFood({
    required this.id,
    this.name = '',
    this.nickname = '',
    this.serving = '',
    this.servingG = 0,
    this.kcal = 0,
    this.protein = 0,
    this.fat = 0,
    this.carbs = 0,
    this.sourceUrl = '',
  });

  /// Short name for chips and lists.
  String get label => nickname.isNotEmpty ? nickname : name;

  factory MyFood.fromJson(Map<String, dynamic> j) => MyFood(
    id: j['id'],
    name: j['name'] ?? '',
    nickname: j['nickname'] ?? '',
    serving: j['serving'] ?? '',
    servingG: _n(j['serving_g']),
    kcal: _n(j['kcal']),
    protein: _n(j['protein_g']),
    fat: _n(j['fat_g']),
    carbs: _n(j['carbs_g']),
    sourceUrl: j['source_url'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'nickname': nickname,
    'serving': serving,
    'serving_g': servingG,
    'kcal': kcal,
    'protein_g': protein,
    'fat_g': fat,
    'carbs_g': carbs,
    'source_url': sourceUrl,
  };

  /// One line for Claude.
  String describe() {
    final nick = nickname.isEmpty || nickname == name
        ? ''
        : ' (I call it "$nickname")';
    final size = [
      if (serving.isNotEmpty) serving,
      if (servingG > 0) '${_s(servingG)} g',
    ].join(', ');
    return '- $name$nick: one serving${size.isEmpty ? '' : ' ($size)'} = '
        '${_s(kcal)} kcal, protein ${_s(protein)} g, fat ${_s(fat)} g, '
        'carbs ${_s(carbs)} g';
  }
}

/// Label values found on the web.
class ProductInfo {
  final bool found;
  final String name, serving, sourceUrl, notes;
  final double servingG, kcal, protein, fat, carbs;

  ProductInfo.fromJson(Map<String, dynamic> j)
    : found = j['found'] == true,
      name = '${j['name'] ?? ''}'.trim(),
      serving = '${j['serving'] ?? ''}'.trim(),
      sourceUrl = '${j['source_url'] ?? ''}'.trim(),
      notes = '${j['notes'] ?? ''}'.trim(),
      servingG = _n(j['serving_g']),
      kcal = _n(j['kcal']),
      protein = _n(j['protein_g']),
      fat = _n(j['fat_g']),
      carbs = _n(j['carbs_g']);
}

/// The user's products and standing note as text for an estimate ('' = none).
String foodContext(AppStore st) {
  final foods = st.myFoods.where((f) => f.name.isNotEmpty);
  final note = st.settings.foodNote.trim();
  return [
    if (foods.isNotEmpty)
      'My own products, values from the label:\n'
          '${foods.map((f) => f.describe()).join('\n')}',
    if (note.isNotEmpty) 'About me and how I eat: $note',
  ].join('\n\n');
}
