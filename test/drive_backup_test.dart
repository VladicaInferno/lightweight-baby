import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lightweight_baby/cloud/analysis_export.dart';
import 'package:lightweight_baby/cloud/drive_backup.dart';
import 'package:lightweight_baby/models.dart';
import 'package:lightweight_baby/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final lib = File('assets/exercises.json').readAsStringSync();

  Future<AppStore> withData() async {
    final dir = await Directory.systemTemp.createTemp('lwb');
    final st = AppStore.instance..resetForTest();
    await st.load(dir: dir, libraryJson: lib);
    final p = st.activePlan!;
    final s = st.startSession(p, 0);
    final ex = p.days[0].items.first.exerciseId;
    st.recordEntry(
      s,
      SetEntry(
        id: 'e1',
        exerciseId: ex,
        weight: 100,
        reps: 6,
        time: DateTime(2026, 12, 1, 18, 30),
      ),
    );
    st.recordEntry(
      s,
      SetEntry(
        id: 'e2',
        exerciseId: p.days[0].items[1].exerciseId,
        skipped: true,
        time: DateTime(2026, 12, 1, 18, 40),
      ),
    );
    st.finishActive(durationMin: 65, calories: 480);
    st.setBodyWeight(DateTime(2026, 12, 1), 84);
    st.setBodyWeight(DateTime(2026, 12, 3), 83);
    st.setBodyWeight(DateTime(2026, 12, 20), 82.5);
    return st;
  }

  test('analysis CSVs are flat and correct', () async {
    final st = await withData();
    final w = const LineSplitter().convert(AnalysisExport.workouts(st));
    expect(w.first, startsWith('date,time,session_id,plan,day,exercise'));
    expect(w.length, 3);
    final cols = w.first.split(',');
    final row = w[1].split(',');
    String v(String c) => row[cols.indexOf(c)];
    expect(v('weight_kg'), '100');
    expect(v('reps'), '6');
    expect(v('est_1rm_kg'), '120');
    expect(v('volume_kg'), '600');
    expect(v('session_duration_min'), '65');
    expect(v('session_calories'), '480');
    expect(w[2].split(',')[cols.indexOf('skipped')], '1');

    final s = const LineSplitter().convert(AnalysisExport.sessions(st));
    expect(s.length, 2);
    expect(s[1], contains(',1,1,600,65,480,'));

    final b = const LineSplitter().convert(AnalysisExport.bodyWeight(st));
    expect(b, [
      'date,weight_kg,avg_7d_kg',
      '2026-12-01,84,84',
      '2026-12-03,83,83.5',
      '2026-12-20,82.5,82.5',
    ]);
  });

  test(
    'Drive client creates folder + file, then overwrites in place',
    () async {
      final files = <String, Map<String, Object?>>{}; // id -> meta
      final calls = <String>[];
      var n = 0;
      final mock = MockClient((req) async {
        expect(req.headers['Authorization'], 'Bearer tok');
        calls.add('${req.method} ${req.url.path}');
        if (req.method == 'GET' && req.url.path == '/drive/v3/files') {
          final q = req.url.queryParameters['q']!;
          final name = RegExp(r"name = '([^']*)'").firstMatch(q)!.group(1);
          final parent = RegExp(r"'([^']*)' in parents")
              .firstMatch(q)!
              .group(1);
          final hits = files.entries
              .where(
                (e) => e.value['name'] == name && e.value['parent'] == parent,
              )
              .map((e) => {'id': e.key})
              .toList();
          return http.Response(jsonEncode({'files': hits}), 200);
        }
        if (req.method == 'POST' && req.url.path == '/drive/v3/files') {
          final j = jsonDecode(req.body) as Map;
          final id = 'f${n++}';
          files[id] = {
            'name': j['name'],
            'parent': (j['parents'] as List).isEmpty ? 'root' : j['parents'][0],
          };
          return http.Response(jsonEncode({'id': id}), 200);
        }
        if (req.method == 'POST' && req.url.path == '/upload/drive/v3/files') {
          expect(req.headers['Content-Type'], startsWith('multipart/related'));
          final meta = RegExp(r'\{.*?\}').firstMatch(req.body)!.group(0)!;
          final j = jsonDecode(meta) as Map;
          final id = 'f${n++}';
          files[id] = {
            'name': j['name'],
            'parent': j['parents'][0],
            'body': req.body.split('\r\n\r\n')[2].split('\r\n--')[0],
          };
          return http.Response(jsonEncode({'id': id}), 200);
        }
        if (req.method == 'PATCH') {
          final id = req.url.pathSegments.last;
          files[id]!['body'] = req.body;
          return http.Response('{}', 200);
        }
        return http.Response('nope', 500);
      });

      var api = DriveApi(mock, 'tok');
      final folder = await api.ensureFolder('Lightweight Baby', null);
      await api.put(folder, 'workouts.csv', 'a,b\n1,2\n', 'text/csv');
      expect(files[folder]!['parent'], 'root');
      expect(
        files.values.where((f) => f['name'] == 'workouts.csv').single['body'],
        'a,b\n1,2\n',
      );

      api = DriveApi(mock, 'tok');
      final again = await api.ensureFolder('Lightweight Baby', null);
      expect(again, folder);
      await api.put(again, 'workouts.csv', 'a,b\n3,4\n', 'text/csv');
      expect(files.length, 2, reason: 'no duplicates');
      expect(
        files.values.where((f) => f['name'] == 'workouts.csv').single['body'],
        'a,b\n3,4\n',
      );
      expect(calls.where((c) => c.startsWith('PATCH')).length, 1);
    },
  );

  test(
    'Drive client turns 401 into re-auth and errors into messages',
    () async {
      final api401 = DriveApi(
        MockClient((_) async => http.Response('', 401)),
        'tok',
      );
      expect(
        api401.ensureFolder('x', null),
        throwsA(isNot(isA<SocketException>())),
      );
      final api403 = DriveApi(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'message': 'Google Drive API has not been used in project 1 before or it is disabled.',
              },
            }),
            403,
          ),
        ),
        'tok',
      );
      await expectLater(
        api403.ensureFolder('x', null),
        throwsA(predicate((e) => '$e'.contains('Drive API is not enabled'))),
      );
    },
  );
}
