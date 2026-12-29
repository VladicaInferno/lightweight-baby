import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../csv_io.dart';
import '../health/health_sync.dart';
import '../store.dart';
import 'analysis_export.dart';
import '../l10n.dart';

/// Automatic backup to the user's Google Drive.
///
/// Uses only the `drive.file` scope: the app can see and change only the files
/// it created itself (the "Lightweight Baby" folder), nothing else in Drive.
/// No server and no client secret: Android authorizes the app by its package
/// name + signing certificate (registered once in Google Cloud). iOS uses an
/// iOS OAuth client id, passed at build time with
/// `--dart-define=IOS_GOOGLE_CLIENT_ID=...` (its reversed form is the URL
/// scheme in ios/Flutter/GoogleSignIn.xcconfig). Without it the feature is
/// switched off on iOS.
///
/// When it runs (if connected and auto backup is on):
///  * ~20 s after any change, but never in the middle of a workout
///    (so: right after a workout is finished, after a weigh-in, etc.);
///  * when the app goes to background with unsaved changes;
///  * at app start / resume if the last backup is older than a day.
class DriveBackup extends ChangeNotifier with WidgetsBindingObserver {
  DriveBackup._();
  static final DriveBackup instance = DriveBackup._();

  static const scopes = ['https://www.googleapis.com/auth/drive.file'];
  static const folderName = 'Lightweight Baby';
  static const _folderMime = 'application/vnd.google-apps.folder';
  static const _api = 'https://www.googleapis.com/drive/v3';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3';
  static const iosClientId = String.fromEnvironment('IOS_GOOGLE_CLIENT_ID');

  /// False on an iOS build made without a Google client id.
  static bool get available => !Platform.isIOS || iosClientId.isNotEmpty;

  // persisted state
  bool connected = false;
  bool auto = true;
  String? email;
  DateTime? lastBackup;
  String? lastError;
  bool dirty = false;

  bool busy = false;
  bool needsSignIn = false;

  File? _file;
  Timer? _debounce;
  bool _started = false;
  http.Client Function() clientFactory = http.Client.new;

  // ------------------------------------------------------------- lifecycle

  Future<void> start() async {
    if (_started) return;
    _started = true;
    final dir = await getApplicationDocumentsDirectory();
    _file = File('${dir.path}/drive_backup.json');
    try {
      if (await _file!.exists()) {
        final j = jsonDecode(await _file!.readAsString()) as Map;
        connected = j['connected'] == true;
        auto = j['auto'] != false;
        email = j['email'] as String?;
        lastBackup = DateTime.tryParse('${j['lastBackup']}');
        lastError = j['lastError'] as String?;
        dirty = j['dirty'] == true;
      }
    } catch (e) {
      debugPrint('drive_backup.json unreadable: $e');
    }
    try {
      if (available) {
        await GoogleSignIn.instance.initialize(
          clientId: Platform.isIOS ? iosClientId : null,
        );
      }
    } catch (e) {
      debugPrint('GoogleSignIn init failed: $e');
    }
    AppStore.instance.addListener(_onStoreChanged);
    WidgetsBinding.instance.addObserver(this);
    notifyListeners();
    _maybeDaily();
  }

  Future<void> _persist() async {
    final f = _file;
    if (f == null) return;
    try {
      await f.writeAsString(
        jsonEncode({
          'connected': connected,
          'auto': auto,
          'email': email,
          'lastBackup': lastBackup?.toIso8601String(),
          'lastError': lastError,
          'dirty': dirty,
        }),
      );
    } catch (e) {
      debugPrint('drive_backup.json write failed: $e');
    }
  }

  void _onStoreChanged() {
    if (!connected) return;
    if (!dirty) {
      dirty = true;
      _persist();
    }
    if (!auto) return;
    _debounce?.cancel();
    // during a workout every set is a change: wait until it is finished
    if (AppStore.instance.active != null) return;
    _debounce = Timer(const Duration(seconds: 20), () => backup());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!connected || !auto) return;
    if (state == AppLifecycleState.paused) {
      if (dirty && AppStore.instance.active == null) {
        _debounce?.cancel();
        backup();
      }
    } else if (state == AppLifecycleState.resumed) {
      _maybeDaily();
    }
  }

  void _maybeDaily() {
    if (!connected || !auto) return;
    final last = lastBackup;
    final stale = last == null || DateTime.now().difference(last).inHours >= 23;
    if (stale || dirty) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 5), () => backup());
    }
  }

  // ------------------------------------------------------------------ auth

  /// Interactive: shows the Google account picker and the consent screen.
  /// Returns null on success, or an error message.
  Future<String?> connect() async {
    if (!available)
      return tr('Google Drive backup is not set up in this build');
    try {
      final authz = await GoogleSignIn.instance.authorizationClient
          .authorizeScopes(scopes);
      connected = true;
      needsSignIn = false;
      lastError = null;
      dirty = true;
      email = await _fetchEmail(authz.accessToken);
      await _persist();
      notifyListeners();
      final err = await backup(interactive: true);
      return err;
    } on GoogleSignInException catch (e) {
      final msg = e.code == GoogleSignInExceptionCode.canceled
          ? (Platform.isIOS
                ? tr('Sign-in canceled.')
                : 'Sign-in canceled. If you picked an account and still see this, '
                      'the Google Cloud setup (package name / SHA-1) does not match.')
          : 'Google sign-in failed: ${e.code.name} ${e.description ?? ''}';
      return msg;
    } catch (e) {
      return tr('Google sign-in failed: {0}', [e]);
    }
  }

  Future<void> disconnect() async {
    _debounce?.cancel();
    try {
      final authz = await GoogleSignIn.instance.authorizationClient
          .authorizationForScopes(scopes);
      if (authz != null) {
        await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(
          accessToken: authz.accessToken,
        );
      }
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    connected = false;
    email = null;
    needsSignIn = false;
    lastError = null;
    await _persist();
    notifyListeners();
  }

  void setAuto(bool v) {
    auto = v;
    _persist();
    notifyListeners();
    if (v) _maybeDaily();
  }

  Future<String?> _token({required bool interactive}) async {
    final c = GoogleSignIn.instance.authorizationClient;
    var authz = await c.authorizationForScopes(scopes);
    if (authz == null && interactive) authz = await c.authorizeScopes(scopes);
    return authz?.accessToken;
  }

  Future<String?> _fetchEmail(String token) async {
    final client = clientFactory();
    try {
      final r = await client.get(
        Uri.parse('$_api/about?fields=user(emailAddress)'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (r.statusCode != 200) return null;
      return (jsonDecode(r.body)['user'] as Map?)?['emailAddress'] as String?;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  // ---------------------------------------------------------------- backup

  /// Uploads all files. Returns null on success, or an error message.
  Future<String?> backup({bool interactive = false}) async {
    if (!connected) return tr('Google Drive is not connected');
    if (busy) return null;
    busy = true;
    notifyListeners();
    _debounce?.cancel();
    final startedDirty = dirty;
    dirty = false; // changes made during the upload set it again
    String? err;
    try {
      var token = await _token(interactive: interactive);
      if (token == null) {
        needsSignIn = true;
        throw _DriveError(tr('Sign in to Google again (tap Connect)'));
      }
      try {
        await _uploadAll(token);
      } on _AuthExpired {
        await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(
          accessToken: token,
        );
        token = await _token(interactive: interactive);
        if (token == null) {
          needsSignIn = true;
          throw _DriveError(tr('Sign in to Google again (tap Connect)'));
        }
        await _uploadAll(token);
      }
      needsSignIn = false;
      lastBackup = DateTime.now();
      lastError = null;
    } on _DriveError catch (e) {
      err = e.message;
    } on SocketException {
      err = tr('No internet connection');
    } on GoogleSignInException catch (e) {
      err = 'Google sign-in: ${e.code.name}';
    } catch (e) {
      err = '$e';
    }
    if (err != null) {
      lastError = err;
      dirty = dirty || startedDirty;
    }
    busy = false;
    await _persist();
    notifyListeners();
    return err;
  }

  Future<void> _uploadAll(String token) async {
    final st = AppStore.instance;
    final now = DateTime.now();
    final full = CsvIO.export(st);
    final api = DriveApi(clientFactory(), token);
    try {
      final folder = await api.ensureFolder(folderName, null);
      final history = await api.ensureFolder('history', folder);
      await api.put(folder, 'lightweight_baby_backup.csv', full, 'text/csv');
      await api.put(
        folder,
        'workouts.csv',
        AnalysisExport.workouts(st),
        'text/csv',
      );
      await api.put(
        folder,
        'sessions.csv',
        AnalysisExport.sessions(st),
        'text/csv',
      );
      await api.put(
        folder,
        'body_weight.csv',
        AnalysisExport.bodyWeight(st),
        'text/csv',
      );
      await api.put(folder, 'food.csv', AnalysisExport.food(st), 'text/csv');
      await api.put(
        folder,
        'daily_nutrition.csv',
        AnalysisExport.dailyNutrition(st),
        'text/csv',
      );
      await api.put(
        folder,
        'profile.csv',
        AnalysisExport.profile(st),
        'text/csv',
      );
      for (final (name, csv) in [
        ('health_daily.csv', AnalysisExport.healthDaily(st)),
        ('sleep.csv', AnalysisExport.sleep(st)),
        ('watch_workouts.csv', AnalysisExport.watchWorkouts(st)),
        ('health_food.csv', AnalysisExport.healthFood(st)),
        if (HealthSync.instance.kcalRecords.isNotEmpty)
          (
            'watch_kcal_records.csv',
            AnalysisExport.watchKcalRecords(HealthSync.instance.kcalRecords),
          ),
      ]) {
        await api.put(folder, name, csv, 'text/csv');
      }
      await _uploadPhotos(api, folder);
      await api.put(
        folder,
        'README.md',
        AnalysisExport.readme(now),
        'text/markdown',
      );
      await api.put(
        history,
        'backup_${DateFormat('yyyy-MM-dd').format(now)}.csv',
        full,
        'text/csv',
      );
    } finally {
      api.close();
    }
  }
}

/// Uploads meal photos that are not in Drive yet (or renames them when the
/// meal time was changed). Each photo is uploaded only once.
Future<void> _uploadPhotos(DriveApi api, String folder) async {
  final st = AppStore.instance;
  final names = AnalysisExport.photoNames(st);
  final pending = st.meals
      .where((m) => names[m.id] != null && m.photoDrive != names[m.id])
      .toList();
  if (pending.isEmpty) return;
  final food = await api.ensureFolder('food', folder);
  var changed = false;
  try {
    for (final m in pending) {
      final f = await st.photoFile(m);
      if (f == null) continue;
      final name = names[m.id]!;
      final old = m.photoDrive;
      if (old != null && await api.rename(food, old, name)) {
        // renamed in place
      } else {
        await api.putBytes(food, name, await f.readAsBytes(), 'image/jpeg');
      }
      m.photoDrive = name;
      changed = true;
    }
  } finally {
    // saved quietly: this is bookkeeping, not a change worth a new backup
    if (changed) await st.save();
  }
}

class _DriveError implements Exception {
  const _DriveError(this.message);
  final String message;
  @override
  String toString() => message;
}

class _AuthExpired implements Exception {}

/// Minimal Drive v3 REST client (only what the backup needs). Public for tests.
class DriveApi {
  DriveApi(this._c, this._token);
  final http.Client _c;
  final String _token;

  Map<String, String> get _h => {'Authorization': 'Bearer $_token'};

  void close() => _c.close();

  void _check(http.Response r, String what) {
    if (r.statusCode == 401) throw _AuthExpired();
    if (r.statusCode >= 300) {
      String msg = r.body;
      try {
        msg = (jsonDecode(r.body)['error']?['message'] ?? r.body).toString();
      } catch (_) {}
      if (r.statusCode == 403 && msg.contains('has not been used')) {
        msg = tr('Google Drive API is not enabled in the Google Cloud project');
      }
      throw _DriveError('$what failed (${r.statusCode}): $msg');
    }
  }

  static String _q(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll("'", r"\'");

  Future<String?> _find(String name, String? parent, {String? mime}) async {
    final q = StringBuffer("name = '${_q(name)}' and trashed = false");
    q.write(" and '${parent ?? 'root'}' in parents");
    if (mime != null) q.write(" and mimeType = '$mime'");
    final r = await _c.get(
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'q': q.toString(),
        'spaces': 'drive',
        'fields': 'files(id,modifiedTime)',
        'orderBy': 'modifiedTime desc',
        'pageSize': '10',
      }),
      headers: _h,
    );
    _check(r, 'Drive search');
    final files = (jsonDecode(r.body)['files'] as List?) ?? const [];
    return files.isEmpty ? null : (files.first as Map)['id'] as String;
  }

  Future<String> ensureFolder(String name, String? parent) async {
    final id = await _find(name, parent, mime: DriveBackup._folderMime);
    if (id != null) return id;
    final r = await _c.post(
      Uri.parse('${DriveBackup._api}/files?fields=id'),
      headers: {..._h, 'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode({
        'name': name,
        'mimeType': DriveBackup._folderMime,
        'parents': [?parent],
      }),
    );
    _check(r, 'Create folder');
    return jsonDecode(r.body)['id'] as String;
  }

  /// Renames [from] to [to] inside [parent]. False when [from] is not there.
  Future<bool> rename(String parent, String from, String to) async {
    final id = await _find(from, parent);
    if (id == null) return false;
    final existing = await _find(to, parent);
    if (existing != null) return true; // already there
    final r = await _c.patch(
      Uri.parse('${DriveBackup._api}/files/$id?fields=id'),
      headers: {..._h, 'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode({'name': to}),
    );
    _check(r, 'Rename $from');
    return true;
  }

  /// Creates or overwrites [name] inside [parent].
  Future<void> put(String parent, String name, String content, String mime) =>
      putBytes(parent, name, utf8.encode(content), '$mime; charset=utf-8');

  /// Creates or overwrites [name] inside [parent] with raw bytes.
  Future<void> putBytes(
    String parent,
    String name,
    List<int> bytes,
    String mime,
  ) async {
    final id = await _find(name, parent);
    if (id != null) {
      final r = await _c.patch(
        Uri.parse('${DriveBackup._upload}/files/$id?uploadType=media'),
        headers: {..._h, 'Content-Type': mime},
        body: bytes,
      );
      _check(r, 'Upload $name');
      return;
    }
    const boundary = 'lwb-boundary-7f3a9c';
    final meta = jsonEncode({
      'name': name,
      'parents': [parent],
      'mimeType': mime.split(';').first,
    });
    final body = <int>[
      ...utf8.encode(
        '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n'
        '$meta\r\n--$boundary\r\nContent-Type: $mime\r\n\r\n',
      ),
      ...bytes,
      ...utf8.encode('\r\n--$boundary--\r\n'),
    ];
    final r = await _c.post(
      Uri.parse('${DriveBackup._upload}/files?uploadType=multipart&fields=id'),
      headers: {..._h, 'Content-Type': 'multipart/related; boundary=$boundary'},
      body: body,
    );
    _check(r, 'Upload $name');
  }
}
