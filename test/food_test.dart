import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lightweight_baby/cloud/analysis_export.dart';
import 'package:lightweight_baby/csv_io.dart';
import 'package:lightweight_baby/l10n.dart';
import 'package:lightweight_baby/l10n_uk.dart';
import 'package:lightweight_baby/food/food_ai.dart';
import 'package:lightweight_baby/food/meal.dart';
import 'package:lightweight_baby/food/my_food.dart';
import 'package:lightweight_baby/food/nutrition.dart';
import 'package:lightweight_baby/models.dart';
import 'package:lightweight_baby/screens/settings.dart';
import 'package:lightweight_baby/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lightweight_baby/store.dart';

void main() {
  setUpAll(() => initializeDateFormatting());
  TestWidgetsFlutterBinding.ensureInitialized();
  final lib = File('assets/exercises.json').readAsStringSync();

  Future<AppStore> fresh() async {
    final dir = await Directory.systemTemp.createTemp('lwb');
    final st = AppStore.instance..resetForTest();
    await st.load(dir: dir, libraryJson: lib);
    st.settings
      ..sex = 'male'
      ..birthYear = 1994
      ..heightCm = 180;
    return st;
  }

  Meal meal(DateTime t, double kcal, {String? photo}) => Meal(
    id: newId('meal'),
    time: t,
    type: mealTypeFor(t),
    name: 'Dish',
    kcal: kcal,
    protein: kcal / 20,
    fat: kcal / 40,
    carbs: kcal / 10,
    photo: photo,
    source: photo == null ? 'text' : 'photo',
  );

  test('Mifflin-St Jeor', () {
    // 10*80 + 6.25*180 - 5*32 + 5 = 1770
    expect(
      mifflinBmr(sex: 'male', weightKg: 80, heightCm: 180, age: 32),
      closeTo(1770, 0.01),
    );
    expect(
      mifflinBmr(sex: 'female', weightKg: 60, heightCm: 165, age: 30),
      closeTo(1320.25, 0.01),
    );
    expect(mifflinBmr(sex: '', weightKg: 80, heightCm: 180, age: 32), isNull);
  });

  test('day balance: estimate, watch, target, forecast', () async {
    final st = await fresh();
    final now = DateTime(2026, 12, 11, 20);
    for (var d = 0; d < 21; d++) {
      st.bodyWeights.add(
        BodyWeightEntry(
          date: dateOnly(now.subtract(Duration(days: 20 - d))),
          kg: 82 - d * 0.05,
        ),
      );
    }
    final n0 = Nutrition(st, now: now);
    final bmr = n0.bmrOn(now)!;
    // without watch: BMR × activity (light 1.375)
    final day0 = n0.day(now.subtract(const Duration(days: 1)));
    expect(day0.source, BurnSource.estimate);
    expect(day0.burned, closeTo(bmr * 1.375, 5));

    // watch data for the last 7 days: 600 active kcal
    st.settings.healthConnect = true;
    st.dayEnergy = {
      for (var d = 1; d <= 7; d++)
        dateKey(now.subtract(Duration(days: d))): DayEnergy(
          date: dateOnly(now.subtract(Duration(days: d))),
          activeKcal: 600,
          steps: 8000,
        ),
    };
    // 2300 kcal eaten each day
    for (var d = 1; d <= 7; d++) {
      final day = dateOnly(now.subtract(Duration(days: d)));
      st.meals.add(meal(day.add(const Duration(hours: 9)), 700));
      st.meals.add(meal(day.add(const Duration(hours: 14)), 900));
      st.meals.add(meal(day.add(const Duration(hours: 20)), 700));
    }
    final n = Nutrition(st, now: now);
    final y = n.day(now.subtract(const Duration(days: 1)));
    expect(y.source, BurnSource.watch);
    expect(y.eaten.kcal, 2300);
    expect(y.burned, closeTo(n.bmrOn(y.date)! + 600, 0.1));
    expect(y.balance, closeTo(2300 - y.burned!, 0.1));

    st.settings
      ..goal = 'cut'
      ..goalRateG = 500;
    final exp = n.expectedBurn()!;
    expect(n.target(), closeTo(exp - 500 * 7.7 / 7, 1));
    st.settings.kcalTarget = 2200;
    expect(n.target(), 2200);

    final f = n.forecast();
    expect(f.days, 7);
    expect(f.kgPerWeekCalories, closeTo(f.avgBalance! * 7 / 7700, 1e-9));
    expect(f.kgPerWeekScale, closeTo(-0.35, 0.01)); // -0.05 kg/day
  });

  test('CSV backup keeps meals and the profile', () async {
    final st = await fresh();
    final m = meal(DateTime(2026, 12, 10, 8, 15), 520, photo: 'x.jpg')
      ..items = [
        FoodItem(name: 'Oats', grams: 80, kcal: 300, protein: 10),
        FoodItem(name: 'Milk, "2%"', grams: 200, kcal: 220, protein: 7),
      ]
      ..model = 'claude-haiku-5-5'
      ..confidence = 'high'
      ..aiNote = 'Clear photo, ok'
      ..note = 'oats 80 g';
    st.meals.add(m);
    st.settings.goal = 'bulk';
    final csv = CsvIO.export(st);

    final st2 = await fresh();
    st2.settings
      ..sex = ''
      ..heightCm = 0;
    final r = CsvIO.import(st2, csv);
    expect(r.meals, 1);
    final m2 = st2.meals.single;
    expect(m2.id, m.id);
    expect(m2.kcal, 520);
    expect(m2.items.length, 2);
    expect(m2.items[1].name, 'Milk, "2%"');
    expect(m2.photo, 'x.jpg');
    expect(m2.note, 'oats 80 g');
    expect(st2.settings.sex, 'male');
    expect(st2.settings.heightCm, 180);
    expect(st2.settings.goal, 'bulk');
  });

  test('Drive files: food.csv, photo names, daily nutrition', () async {
    final st = await fresh();
    final t = DateTime(2026, 12, 10, 13, 5);
    st.meals.addAll([
      meal(t, 650, photo: 'a.jpg'),
      meal(t, 100, photo: 'b.jpg'),
      meal(t.add(const Duration(hours: 6)), 800),
    ]);
    final names = AnalysisExport.photoNames(st);
    expect(names.values.toList(), [
      '2026-12-10_13-05_lunch.jpg',
      '2026-12-10_13-05_lunch_2.jpg',
    ]);
    final food = AnalysisExport.food(st).trim().split('\n');
    expect(food.first, startsWith('date,time,meal,dish,kcal'));
    expect(food[1], contains('food/2026-12-10_13-05_lunch.jpg'));
    expect(food.length, 4);
    final daily = AnalysisExport.dailyNutrition(st).trim().split('\n');
    expect(daily[1], startsWith('2026-12-10,3,1550,'));
    expect(AnalysisExport.readme(DateTime.now()), contains('food.csv'));
    expect(AnalysisExport.profile(st), contains('height_cm,180'));
  });

  group('Claude API', () {
    Map<String, dynamic> answer(Map<String, dynamic> est) => {
      'id': 'msg_1',
      'type': 'message',
      'model': 'claude-haiku-5-5',
      'role': 'assistant',
      'stop_reason': 'end_turn',
      'content': [
        {'type': 'thinking', 'thinking': '', 'signature': 'x'},
        {'type': 'text', 'text': jsonEncode(est)},
      ],
    };
    final est = {
      'is_food': true,
      'dish': 'Buckwheat with chicken',
      'items': [
        {
          'name': 'Buckwheat',
          'grams': 200,
          'kcal': 220,
          'protein_g': 8,
          'fat_g': 2,
          'carbs_g': 42,
        },
        {
          'name': 'Chicken breast',
          'grams': 150,
          'kcal': 248,
          'protein_g': 46,
          'fat_g': 5.4,
          'carbs_g': 0,
        },
      ],
      'kcal': 468,
      'protein_g': 54,
      'fat_g': 7.4,
      'carbs_g': 42,
      'confidence': 'medium',
      'notes': 'Oil not visible.',
    };

    test('request body', () {
      final b = FoodAI.requestBody(
        model: 'claude-haiku-5-5',
        jpeg: Uint8List.fromList([1, 2, 3]),
        text: 'rice 200 g',
      );
      expect(b['model'], 'claude-haiku-5-5');
      expect(b.containsKey('thinking'), isFalse);
      expect(b.containsKey('temperature'), isFalse);
      final oc = b['output_config'] as Map;
      expect((oc['format'] as Map)['type'], 'json_schema');
      final content = (b['messages'] as List).single['content'] as List;
      expect(content.first['type'], 'image');
      expect(content.first['source']['data'], 'AQID');
      expect(content.last['text'], contains('rice 200 g'));
      // the schema must be strict: every object lists all its keys
      void strict(Map s) {
        if (s['type'] == 'object') {
          expect(s['additionalProperties'], false);
          expect(
            (s['required'] as List).toSet(),
            (s['properties'] as Map).keys.toSet(),
          );
          for (final v in (s['properties'] as Map).values) {
            strict(v as Map);
          }
        } else if (s['type'] == 'array') {
          strict(s['items'] as Map);
        }
      }

      strict(oc['format']['schema'] as Map);
    });

    test('parse answer, refusal, totals fixed from items', () {
      final e = FoodAI.parseResponse(jsonEncode(answer(est)), 'm');
      expect(e.dish, 'Buckwheat with chicken');
      expect(e.kcal, 468);
      expect(e.items.length, 2);
      final wrong = Map<String, dynamic>.from(est)..['kcal'] = 900;
      final e2 = FoodAI.parseResponse(jsonEncode(answer(wrong)), 'm');
      expect(e2.kcal, 468);
      expect(
        () => FoodAI.parseResponse(
          jsonEncode({'stop_reason': 'refusal', 'content': []}),
          'm',
        ),
        throwsA(isA<FoodAIException>()),
      );
    });

    test(
      'estimate: headers, retry without structured output, errors',
      () async {
        FlutterSecureStorage.setMockInitialValues({
          'anthropic_api_key': 'sk-ant-test-123456',
        });
        final ai = FoodAI.instance;
        final bodies = <Map<String, dynamic>>[];
        ai.clientFactory = () => MockClient((req) async {
          expect(req.url.toString(), 'https://api.anthropic.com/v1/messages');
          expect(req.headers['x-api-key'], 'sk-ant-test-123456');
          expect(req.headers['anthropic-version'], '2026-10-21');
          final b = jsonDecode(req.body) as Map<String, dynamic>;
          bodies.add(b);
          if ((b['output_config'] as Map).containsKey('format')) {
            return http.Response(
              jsonEncode({
                'type': 'error',
                'error': {
                  'type': 'invalid_request_error',
                  'message': 'output_config.format: not supported',
                },
              }),
              400,
            );
          }
          return http.Response(
            jsonEncode(answer(est)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });
        final e = await ai.estimate(modelKey: 'sonnet', text: 'buckwheat');
        expect(e.kcal, 468);
        expect(bodies.length, 2);
        expect(bodies.first['model'], 'claude-sonnet-5-5');

        ai.clientFactory = () => MockClient(
          (req) async => http.Response(
            jsonEncode({
              'type': 'error',
              'error': {
                'type': 'invalid_request_error',
                'message': 'Your credit balance is too low to access the API.',
              },
            }),
            400,
          ),
        );
        await expectLater(
          () => ai.estimate(modelKey: 'haiku', text: 'x'),
          throwsA(
            isA<FoodAIException>().having(
              (e) => e.message,
              'message',
              contains('Top up'),
            ),
          ),
        );
        ai.clientFactory = http.Client.new;
      },
    );
  });

  test('Ukrainian: tr, exercise names, Claude asked in Ukrainian', () async {
    final st = await fresh();
    expect(tr('Settings'), 'Settings');
    st.settings.language = 'uk';
    expect(tr('Settings'), isNot('Settings'));
    expect(tr('Settings'), uk['Settings']);
    expect(tr('No such text {0}', [1]), 'No such text 1');
    final bench = st.exercises.firstWhere((e) => e.id == 'bench_press');
    expect(exName(bench), 'Жим лежачи');
    for (final e in st.exercises.where((e) => !e.custom)) {
      expect(ukExercises.containsKey(e.id), isTrue, reason: e.id);
    }
    final b = FoodAI.requestBody(model: 'm', text: 'борщ', lang: 'uk');
    final content = (b['messages'] as List).single['content'] as List;
    expect(content.last['text'], contains('Ukrainian'));
    final en = FoodAI.requestBody(model: 'm', text: 'x');
    expect(
      ((en['messages'] as List).single['content'] as List).last['text'],
      isNot(contains('Ukrainian')),
    );
    final j = st.settings.toJson();
    expect(AppSettings.fromJson(j).language, 'uk');
    st.settings.language = 'en';
  });

  testWidgets('Settings: picking Sonnet shows and saves', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.runAsync(fresh);
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: ListenableBuilder(
          listenable: AppStore.instance,
          builder: (_, _) => const SettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    Icon radio(String label) => tester.widget<Icon>(
      find.descendant(
        of: find.widgetWithText(ListTile, label),
        matching: find.byType(Icon),
      ),
    );
    expect(radio('Haiku 5.5').icon, Icons.radio_button_checked);
    await tester.tap(find.text('Sonnet 5.5'));
    await tester.pump();
    expect(AppStore.instance.settings.aiModel, 'sonnet');
    expect(radio('Sonnet 5.5').icon, Icons.radio_button_checked);
    expect(radio('Haiku 5.5').icon, Icons.radio_button_off);
  });

  test('my products and the standing note go with every estimate', () {
    final st = AppStore.instance..resetForTest();
    expect(foodContext(st), '');
    st.upsertMyFood(
      MyFood(
        id: 'f1',
        name: 'Test Whey, chocolate',
        nickname: 'протеїн',
        serving: '1 scoop',
        servingG: 39,
        kcal: 140,
        protein: 30,
        fat: 1,
        carbs: 2.5,
      ),
    );
    st.settings.foodNote = 'I cook without oil';
    final b = FoodAI.requestBody(
      model: 'm',
      text: 'протеїн ×2',
      context: foodContext(st),
    );
    final text = '${(b['messages'] as List).first['content'].last['text']}';
    expect(text, contains('Test Whey, chocolate (I call it "протеїн")'));
    expect(text, contains('(1 scoop, 39 g) = 140 kcal, protein 30 g'));
    expect(text, contains('carbs 2.5 g'));
    expect(text, contains('I cook without oil'));
    expect(text, endsWith('протеїн ×2'));

    // survive the CSV backup
    final csv = CsvIO.export(st);
    st.resetForTest();
    CsvIO.import(st, csv);
    expect(st.myFoods.single.toJson()['kcal'], 140);
    expect(st.myFoods.single.nickname, 'протеїн');
    expect(st.settings.foodNote, 'I cook without oil');
  });

  test('product lookup: pause, answer after a search, nothing found', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final ai = FoodAI.instance;
    await ai.setKey('sk-ant-test-1234567890');
    final sent = <Map<String, dynamic>>[];
    http.Response ok(Map<String, dynamic> j) => http.Response.bytes(
      utf8.encode(jsonEncode(j)),
      200,
      headers: {'content-type': 'application/json'},
    );
    final paused = [
      {'type': 'server_tool_use', 'id': 's1', 'name': 'web_search'},
    ];
    ai.clientFactory = () => MockClient((req) async {
      sent.add(jsonDecode(req.body) as Map<String, dynamic>);
      if (sent.length == 1) {
        return ok({'stop_reason': 'pause_turn', 'content': paused});
      }
      return ok({
        'stop_reason': 'end_turn',
        'content': [
          {'type': 'text', 'text': 'Found it. '},
          {
            'type': 'text',
            'text':
                '{"found": true, "name": "Test Whey", "serving": "1 scoop", '
                '"serving_g": 39, "kcal": 140, "protein_g": 30, "fat_g": 1, '
                '"carbs_g": 2, "source_url": "https://example.com/w", '
                '"notes": ""}',
          },
        ],
      });
    });
    final p = await ai.lookupProduct('test whey');
    expect(p.kcal, 140);
    expect(p.sourceUrl, 'https://example.com/w');
    expect(sent.length, 2);
    expect(sent.last['messages'][1]['content'], paused); // sent back unchanged
    expect(sent.first['tools'].single['name'], 'web_search');

    expect(
      () => FoodAI.parseProduct({
        'stop_reason': 'end_turn',
        'content': [
          {'type': 'text', 'text': '{"found": false, "kcal": 0}'},
        ],
      }),
      throwsA(isA<FoodAIException>()),
    );
    ai.clientFactory = http.Client.new;
    await ai.setKey(null);
  });
}
