import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What plays on the phone right now.
class Track {
  final String title;
  final String artist;
  final bool playing;

  /// Package of the player app ('' = unknown).
  final String app;
  final Uint8List? art;

  const Track({
    this.title = '',
    this.artist = '',
    this.playing = false,
    this.app = '',
    this.art,
  });
}

/// Shows and controls the music of other apps (YouTube Music, YouTube,
/// Spotify…) through Android's media sessions.
///
/// Play / pause / next / previous work without any permission (they are sent
/// like headset buttons). The track name needs "notification access": that is
/// the only way Android shows one app another app's media session. The app's
/// listener service reads no notifications.
class NowPlaying extends ChangeNotifier {
  NowPlaying._();
  static final NowPlaying instance = NowPlaying._();

  static const _ch = MethodChannel('lwb/media');

  /// Android only: iOS does not let apps control other players.
  bool get supported => debugSupported ?? Platform.isAndroid;

  @visibleForTesting
  bool? debugSupported;

  /// Notification access is given, so track names are available.
  bool access = false;
  Track? track;

  Timer? _timer;
  int _users = 0;
  bool _busy = false;
  String _artKey = '';
  Uint8List? _art;

  /// Starts watching the player. Balance every call with [stop].
  void start() {
    if (++_users > 1) return;
    refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
  }

  void stop() {
    if (--_users > 0) return;
    _users = 0;
    _timer?.cancel();
    _timer = null;
  }

  Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    try {
      final m = await _ch.invokeMapMethod<String, Object?>('state', _artKey);
      if (m == null) return;
      final had = track;
      final hadAccess = access;
      access = m['access'] == true;
      final key = '${m['artKey'] ?? ''}';
      if (key != _artKey) {
        _artKey = key;
        _art = m['art'] as Uint8List?;
      }
      final t = Track(
        title: '${m['title'] ?? ''}',
        artist: '${m['artist'] ?? ''}',
        playing: m['playing'] == true,
        app: '${m['app'] ?? ''}',
        art: _art,
      );
      track = t;
      if (had == null ||
          hadAccess != access ||
          had.title != t.title ||
          had.artist != t.artist ||
          had.playing != t.playing ||
          had.app != t.app ||
          !identical(had.art, t.art)) {
        notifyListeners();
      }
    } on MissingPluginException {
      stop();
    } on PlatformException catch (e) {
      debugPrint('media: $e');
    } finally {
      _busy = false;
    }
  }

  Future<void> _send(String method) async {
    try {
      await _ch.invokeMethod<void>(method);
    } catch (e) {
      debugPrint('media $method: $e');
    }
    // the player needs a moment before its state changes
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await refresh();
  }

  Future<void> toggle() => _send(track?.playing == true ? 'pause' : 'play');
  Future<void> next() => _send('next');
  Future<void> previous() => _send('previous');

  /// Opens the app that plays now, or YouTube Music. False if neither works.
  Future<bool> openPlayer() async {
    try {
      return await _ch.invokeMethod<bool>('openPlayer') ?? false;
    } catch (e) {
      debugPrint('media open: $e');
      return false;
    }
  }

  /// Android's switch for notification access.
  Future<void> openAccessSettings() => _open('openAccess');

  /// The app's info page, where "Allow restricted settings" is.
  Future<void> openAppInfo() => _open('openAppInfo');

  Future<void> _open(String m) async {
    try {
      await _ch.invokeMethod<void>(m);
    } catch (e) {
      debugPrint('media $m: $e');
    }
  }

  @visibleForTesting
  void debugSet({required bool access, Track? track}) {
    this.access = access;
    this.track = track;
    notifyListeners();
  }
}
