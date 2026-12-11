import '../models.dart';
import '../l10n.dart';

enum MealType { breakfast, lunch, dinner, snack }

MealType mealTypeFrom(String? s) => MealType.values.firstWhere(
  (k) => k.name == s,
  orElse: () => MealType.snack,
);

/// A sensible default for a meal eaten at [t].
MealType mealTypeFor(DateTime t) {
  final h = t.hour + t.minute / 60;
  if (h >= 5 && h < 11) return MealType.breakfast;
  if (h >= 11.5 && h < 16) return MealType.lunch;
  if (h >= 17.5 && h < 22) return MealType.dinner;
  return MealType.snack;
}

String mealLabel(MealType t) => switch (t) {
  MealType.breakfast => tr('Breakfast'),
  MealType.lunch => tr('Lunch'),
  MealType.dinner => tr('Dinner'),
  MealType.snack => tr('Snack'),
};

double? _d(dynamic v) => v == null ? null : (v as num).toDouble();

/// One food in a meal, as estimated by Claude (or typed in).
class FoodItem {
  String name;
  double grams;
  double kcal;
  double protein;
  double fat;
  double carbs;

  FoodItem({
    required this.name,
    this.grams = 0,
    this.kcal = 0,
    this.protein = 0,
    this.fat = 0,
    this.carbs = 0,
  });

  factory FoodItem.fromJson(Map<String, dynamic> j) => FoodItem(
    name: '${j['name'] ?? ''}',
    grams: _d(j['grams']) ?? 0,
    kcal: _d(j['kcal']) ?? 0,
    protein: _d(j['protein_g'] ?? j['protein']) ?? 0,
    fat: _d(j['fat_g'] ?? j['fat']) ?? 0,
    carbs: _d(j['carbs_g'] ?? j['carbs']) ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'grams': grams,
    'kcal': kcal,
    'protein_g': protein,
    'fat_g': fat,
    'carbs_g': carbs,
  };

  FoodItem scaled(double f) => FoodItem(
    name: name,
    grams: grams * f,
    kcal: kcal * f,
    protein: protein * f,
    fat: fat * f,
    carbs: carbs * f,
  );

  /// "Rice 200 g · 260 kcal"
  String describe() {
    final g = grams > 0 ? ' ${grams.round()} g' : '';
    return '$name$g · ${kcal.round()} kcal';
  }
}

class Meal {
  final String id;
  DateTime time;
  MealType type;
  String name;
  double kcal;
  double protein;
  double fat;
  double carbs;
  List<FoodItem> items;

  /// photo | text | manual
  String source;

  /// File name of the photo in the app's food_photos folder (null = no photo).
  String? photo;

  /// Name the photo has on Google Drive (null = not uploaded yet).
  String? photoDrive;

  /// Model that made the estimate, e.g. claude-haiku-5-5.
  String? model;

  /// low | medium | high (Claude's own confidence).
  String? confidence;

  /// Claude's short comment about the estimate.
  String aiNote;

  /// What the user typed (description or a hint for the photo).
  String note;

  Meal({
    required this.id,
    required this.time,
    required this.type,
    this.name = '',
    this.kcal = 0,
    this.protein = 0,
    this.fat = 0,
    this.carbs = 0,
    List<FoodItem>? items,
    this.source = 'manual',
    this.photo,
    this.photoDrive,
    this.model,
    this.confidence,
    this.aiNote = '',
    this.note = '',
  }) : items = items ?? [];

  factory Meal.fromJson(Map<String, dynamic> j) => Meal(
    id: j['id'],
    time: DateTime.parse(j['time']),
    type: mealTypeFrom(j['type']),
    name: j['name'] ?? '',
    kcal: _d(j['kcal']) ?? 0,
    protein: _d(j['protein']) ?? 0,
    fat: _d(j['fat']) ?? 0,
    carbs: _d(j['carbs']) ?? 0,
    items: (j['items'] as List? ?? [])
        .map((e) => FoodItem.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    source: j['source'] ?? 'manual',
    photo: j['photo'],
    photoDrive: j['photoDrive'],
    model: j['model'],
    confidence: j['confidence'],
    aiNote: j['aiNote'] ?? '',
    note: j['note'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'time': time.toIso8601String(),
    'type': type.name,
    'name': name,
    'kcal': kcal,
    'protein': protein,
    'fat': fat,
    'carbs': carbs,
    'items': items.map((e) => e.toJson()).toList(),
    'source': source,
    'photo': photo,
    'photoDrive': photoDrive,
    'model': model,
    'confidence': confidence,
    'aiNote': aiNote,
    'note': note,
  };

  /// "Rice 200 g · 260 kcal; Chicken breast 150 g · 248 kcal"
  String itemsText() => items.map((e) => e.describe()).join('; ');
}

/// Energy data of one day read from Health Connect.
class DayEnergy {
  final DateTime date;
  int? activeKcal;
  int? totalKcal;
  int? steps;
  int? bmrKcal;
  String? source;
  DateTime updated;

  DayEnergy({
    required this.date,
    this.activeKcal,
    this.totalKcal,
    this.steps,
    this.bmrKcal,
    this.source,
    DateTime? updated,
  }) : updated = updated ?? DateTime.now();

  factory DayEnergy.fromJson(Map<String, dynamic> j) => DayEnergy(
    date: DateTime.parse(j['date']),
    activeKcal: (j['active'] as num?)?.round(),
    totalKcal: (j['total'] as num?)?.round(),
    steps: (j['steps'] as num?)?.round(),
    bmrKcal: (j['bmr'] as num?)?.round(),
    source: j['source'],
    updated: DateTime.tryParse('${j['updated']}'),
  );

  Map<String, dynamic> toJson() => {
    'date': dateKey(date),
    'active': activeKcal,
    'total': totalKcal,
    'steps': steps,
    'bmr': bmrKcal,
    'source': source,
    'updated': updated.toIso8601String(),
  };
}
