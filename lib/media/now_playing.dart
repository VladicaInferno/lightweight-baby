import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Controls the music of other apps (YouTube Music, YouTube, Spotify…) with
/// the same signals as headset buttons, so it needs no permission.
///
/// There is no track name on purpose: Android shows it only to apps with a
/// notification listener, and Play Protect blocks installing such an APK.
class NowPlaying extends ChangeNotifier {
  NowPlaying._();
  static final NowPlaying instance = NowPlaying._();

  static const _ch = MethodChannel('lwb/media');

  /// Android only: iOS does not let apps control other players.
  bool get supported => debugSupported ?? Platform.isAndroid;

  @visibleForTesting
  bool? debugSupported;

  /// Something plays on the phone right now.
  bool playing = false;

  Timer? _timer;
  int _users = 0;
  bool _busy = false;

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
      final now = await _ch.invokeMethod<bool>('playing') ?? false;
      if (now != playing) {
        playing = now;
        notifyListeners();
      }
    } on MissingPluginException {
      _timer?.cancel();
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

  Future<void> toggle() => _send(playing ? 'pause' : 'play');
  Future<void> next() => _send('next');
  Future<void> previous() => _send('previous');

  /// Opens YouTube Music or another known player. False if none is installed.
  Future<bool> openPlayer() async {
    try {
      return await _ch.invokeMethod<bool>('openPlayer') ?? false;
    } catch (e) {
      debugPrint('media open: $e');
      return false;
    }
  }
}
