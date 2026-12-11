import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'meal.dart';
import '../l10n.dart';

/// Result of one estimate.
class FoodEstimate {
  final bool isFood;
  final String dish;
  final List<FoodItem> items;
  final double kcal, protein, fat, carbs;
  final String confidence;
  final String notes;
  final String model;

  FoodEstimate({
    required this.isFood,
    required this.dish,
    required this.items,
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
    required this.confidence,
    required this.notes,
    required this.model,
  });

  factory FoodEstimate.fromJson(Map<String, dynamic> j, String model) {
    double n(String k) => (j[k] as num?)?.toDouble() ?? 0;
    final items = (j['items'] as List? ?? [])
        .map((e) => FoodItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    var kcal = n('kcal'), p = n('protein_g'), f = n('fat_g'), c = n('carbs_g');
    // the totals should be the sum of the items: use the sum when they disagree
    if (items.isNotEmpty) {
      double sk = 0, sp = 0, sf = 0, sc = 0;
      for (final i in items) {
        sk += i.kcal;
        sp += i.protein;
        sf += i.fat;
        sc += i.carbs;
      }
      if (kcal <= 0 || (sk - kcal).abs() > kcal * 0.1) {
        kcal = sk;
        p = sp;
        f = sf;
        c = sc;
      }
    }
    return FoodEstimate(
      isFood: j['is_food'] != false,
      dish: '${j['dish'] ?? ''}'.trim(),
      items: items,
      kcal: kcal,
      protein: p,
      fat: f,
      carbs: c,
      confidence: '${j['confidence'] ?? ''}',
      notes: '${j['notes'] ?? ''}'.trim(),
      model: model,
    );
  }
}

class FoodAIException implements Exception {
  const FoodAIException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Estimates calories and macros of a meal with the Claude API, using the
/// user's own API key (kept in Android's encrypted storage, never in backups).
class FoodAI {
  FoodAI._();
  static final FoodAI instance = FoodAI._();

  static const models = {
    'haiku': ('claude-haiku-5-5', 'Haiku 5.5', 'fast, ~\$0.001 per photo'),
    'sonnet': (
      'claude-sonnet-5-5',
      'Sonnet 5.5',
      'more accurate, ~\$0.01 per photo',
    ),
  };
  static String modelId(String key) => (models[key] ?? models['haiku']!).$1;

  static const _url = 'https://api.anthropic.com/v1/messages';
  static const _version = '2026-10-21';
  static const _keyName = 'anthropic_api_key';

  FlutterSecureStorage storage = const FlutterSecureStorage();
  http.Client Function() clientFactory = http.Client.new;

  String? _key;
  bool _loaded = false;

  /// Notifies when the key changes.
  final ValueNotifier<bool> hasKeyNotifier = ValueNotifier(false);

  Future<String?> key() async {
    if (!_loaded) {
      try {
        _key = await storage.read(key: _keyName);
      } catch (e) {
        debugPrint('secure storage: $e');
      }
      _loaded = true;
      hasKeyNotifier.value = (_key ?? '').isNotEmpty;
    }
    return _key;
  }

  Future<void> setKey(String? k) async {
    final v = k?.trim() ?? '';
    if (v.isEmpty) {
      await storage.delete(key: _keyName);
      _key = null;
    } else {
      await storage.write(key: _keyName, value: v);
      _key = v;
    }
    _loaded = true;
    hasKeyNotifier.value = v.isNotEmpty;
  }

  /// "sk-ant-…a1B2"
  static String mask(String k) => k.length < 12
      ? '••••'
      : '${k.substring(0, 7)}…${k.substring(k.length - 4)}';

  /// Checks the key without spending anything (lists one model).
  Future<String?> testKey([String? k]) async {
    final key = k ?? await this.key();
    if (key == null || key.isEmpty) return tr('No API key');
    final c = clientFactory();
    try {
      final r = await c
          .get(
            Uri.parse('https://api.anthropic.com/v1/models?limit=1'),
            headers: {'x-api-key': key, 'anthropic-version': _version},
          )
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 200) return null;
      return _error(r.statusCode, r.body);
    } on SocketException {
      return tr('No internet connection');
    } on TimeoutException {
      return tr('No answer from the Claude API (timeout)');
    } catch (e) {
      return '$e';
    } finally {
      c.close();
    }
  }

  static const _system = '''
You are a sports nutritionist who estimates calories and macronutrients of meals
for a strength athlete's food log.

How to estimate:
- Identify every food on the plate (or in the description), including sauces,
  dressings, cooking oil/butter, drinks and bread when visible.
- Estimate each portion in grams from visual cues: a dinner plate is about
  26 cm across, a fork about 19 cm, a tablespoon about 15 ml. Use the cooked
  weight for cooked foods.
- Use standard nutrition data (USDA / food labels) for kcal, protein, fat and
  carbohydrates. Assume typical home cooking (some oil when food is fried).
- If the user's note gives weights, brands, ingredients or the portion eaten,
  trust the note over the photo.
- The totals must equal the sum of the items. Round grams to 5 g, kcal to
  whole numbers and macros to 1 decimal.
- Write dish and item names short and plain (e.g. "Buckwheat with chicken
  breast"). Notes: one or two short sentences on what you were unsure about
  (hidden oil, portion size). Use the language the user asks for (English
  unless told otherwise).
- confidence: high = clear photo of simple foods, medium = usual case,
  low = mixed dishes, hidden ingredients or a poor photo.
- If there is no food or drink at all, set is_food to false and all numbers
  to 0.''';

  static const _schema = {
    'type': 'object',
    'properties': {
      'is_food': {'type': 'boolean'},
      'dish': {'type': 'string'},
      'items': {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {
            'name': {'type': 'string'},
            'grams': {'type': 'number'},
            'kcal': {'type': 'number'},
            'protein_g': {'type': 'number'},
            'fat_g': {'type': 'number'},
            'carbs_g': {'type': 'number'},
          },
          'required': [
            'name',
            'grams',
            'kcal',
            'protein_g',
            'fat_g',
            'carbs_g',
          ],
          'additionalProperties': false,
        },
      },
      'kcal': {'type': 'number'},
      'protein_g': {'type': 'number'},
      'fat_g': {'type': 'number'},
      'carbs_g': {'type': 'number'},
      'confidence': {
        'type': 'string',
        'enum': ['low', 'medium', 'high'],
      },
      'notes': {'type': 'string'},
    },
    'required': [
      'is_food',
      'dish',
      'items',
      'kcal',
      'protein_g',
      'fat_g',
      'carbs_g',
      'confidence',
      'notes',
    ],
    'additionalProperties': false,
  };

  /// Builds the request body. Public for tests.
  static Map<String, dynamic> requestBody({
    required String model,
    Uint8List? jpeg,
    String? text,
    bool structured = true,
    String lang = 'en',
  }) {
    final note = (text ?? '').trim();
    final ask = jpeg != null
        ? (note.isEmpty
              ? 'Estimate this meal.'
              : 'Estimate this meal. My note: $note')
        : 'Estimate this meal from my description: $note';
    return {
      'model': model,
      'max_tokens': 8000,
      'system': structured
          ? _system
          : '$_system\n\nReply with one JSON object only, no other text, with '
                'the keys: is_food, dish, items (name, grams, kcal, protein_g, '
                'fat_g, carbs_g), kcal, protein_g, fat_g, carbs_g, confidence, '
                'notes.',
      'output_config': {
        'effort': 'low',
        if (structured) 'format': {'type': 'json_schema', 'schema': _schema},
      },
      'messages': [
        {
          'role': 'user',
          'content': [
            if (jpeg != null)
              {
                'type': 'image',
                'source': {
                  'type': 'base64',
                  'media_type': 'image/jpeg',
                  'data': base64Encode(jpeg),
                },
              },
            {
              'type': 'text',
              'text': lang == 'uk'
                  ? '$ask\n\nWrite the dish, item names and notes in Ukrainian.'
                  : ask,
            },
          ],
        },
      ],
    };
  }

  /// Parses a Messages API response body. Public for tests.
  static FoodEstimate parseResponse(String body, String model) {
    final j = jsonDecode(body) as Map<String, dynamic>;
    final stop = j['stop_reason'];
    if (stop == 'refusal') {
      throw FoodAIException(
        tr(
          'Claude declined to estimate this. Try another photo or type it in.',
        ),
      );
    }
    final text = [
      for (final b in (j['content'] as List? ?? []))
        if (b is Map && b['type'] == 'text') '${b['text']}',
    ].join();
    if (text.trim().isEmpty) {
      throw FoodAIException(
        stop == 'max_tokens'
            ? tr('The answer was cut off. Try again.')
            : tr('Empty answer from Claude. Try again.'),
      );
    }
    final start = text.indexOf('{'), end = text.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw FoodAIException(tr('Could not read the answer. Try again.'));
    }
    try {
      return FoodEstimate.fromJson(
        jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>,
        (j['model'] as String?) ?? model,
      );
    } on FormatException {
      throw FoodAIException(tr('Could not read the answer. Try again.'));
    }
  }

  static String _error(int code, String body) {
    String msg = '';
    try {
      msg = '${(jsonDecode(body) as Map)['error']?['message'] ?? ''}';
    } catch (_) {}
    final low = msg.toLowerCase();
    if (code == 401)
      return tr('The API key is not valid. Check it in Settings.');
    if (code == 403) return tr('This API key has no access: {0}', [msg]);
    if (low.contains('credit balance')) {
      return tr(
        'Not enough credit. Top up at console.anthropic.com → Billing.',
      );
    }
    if (code == 429)
      return tr('Too many requests or spend limit reached. {0}', [msg]);
    if (code == 529 || code >= 500) {
      return tr('Claude is busy right now. Try again in a minute.');
    }
    return tr('Claude API error {0}: {1}', [code, msg.isEmpty ? body : msg]);
  }

  /// Sends a photo (JPEG) and/or a text description.
  Future<FoodEstimate> estimate({
    required String modelKey,
    Uint8List? jpeg,
    String? text,
  }) async {
    final key = await this.key();
    if (key == null || key.isEmpty) {
      throw FoodAIException(
        tr('Add your Claude API key in Settings → Food AI first.'),
      );
    }
    if (jpeg == null && (text ?? '').trim().isEmpty) {
      throw FoodAIException(tr('Describe the meal or take a photo.'));
    }
    final model = modelId(modelKey);
    Future<http.Response> send(bool structured) async {
      final c = clientFactory();
      try {
        return await c
            .post(
              Uri.parse(_url),
              headers: {
                'x-api-key': key,
                'anthropic-version': _version,
                'content-type': 'application/json',
              },
              body: jsonEncode(
                requestBody(
                  model: model,
                  jpeg: jpeg,
                  text: text,
                  structured: structured,
                  lang: appLang,
                ),
              ),
            )
            .timeout(const Duration(seconds: 90));
      } finally {
        c.close();
      }
    }

    try {
      var r = await send(true);
      // If this model/API version rejects structured output, ask for plain JSON.
      if (r.statusCode == 400 &&
          RegExp(r'output_config|format|schema|effort').hasMatch(r.body)) {
        debugPrint('structured output rejected, retrying: ${r.body}');
        r = await send(false);
      }
      if (r.statusCode != 200) {
        throw FoodAIException(_error(r.statusCode, r.body));
      }
      return parseResponse(utf8.decode(r.bodyBytes), model);
    } on SocketException {
      throw FoodAIException(tr('No internet connection'));
    } on TimeoutException {
      throw FoodAIException(tr('Claude did not answer in time. Try again.'));
    }
  }
}
