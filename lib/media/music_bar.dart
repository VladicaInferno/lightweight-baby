import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'now_playing.dart';

/// Slim player strip on the workout screen: track, previous, play / pause,
/// next. Controls whatever app plays on the phone.
class MusicBar extends StatefulWidget {
  const MusicBar({super.key});

  static bool get shown =>
      NowPlaying.instance.supported && AppStore.instance.settings.musicBar;

  @override
  State<MusicBar> createState() => _MusicBarState();
}

class _MusicBarState extends State<MusicBar> {
  final np = NowPlaying.instance;

  @override
  void initState() {
    super.initState();
    np.start();
  }

  @override
  void dispose() {
    np.stop();
    super.dispose();
  }

  Future<void> _openPlayer() async {
    final ok = await np.openPlayer();
    if (!ok && mounted) toast(context, tr('No music app found'));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: np,
    builder: (context, _) {
      final t = np.track;
      final named = np.access && (t?.title ?? '').isNotEmpty;
      final title = named ? t!.title : tr('Music');
      final sub = named
          ? t!.artist
          : np.access
          ? tr('Tap to open YouTube Music')
          : tr('Tap to show track names');
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
        child: Material(
          color: C.card,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: 50,
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: np.access
                        ? _openPlayer
                        : () => showMusicAccess(context),
                    child: Row(
                      children: [
                        const SizedBox(width: 7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: named && t!.art != null
                                ? Image.memory(
                                    t.art!,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                  )
                                : const ColoredBox(
                                    color: C.redDim,
                                    child: Icon(
                                      Icons.music_note,
                                      size: 20,
                                      color: C.red,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (sub.isNotEmpty)
                                Text(
                                  sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: C.text2,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _btn(Icons.skip_previous_rounded, tr('Previous'), np.previous),
                _btn(
                  t?.playing == true
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  t?.playing == true ? tr('Pause') : tr('Play'),
                  np.toggle,
                  color: C.red,
                ),
                _btn(Icons.skip_next_rounded, tr('Next'), np.next),
                const SizedBox(width: 2),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _btn(
    IconData icon,
    String tip,
    Future<void> Function() onTap, {
    Color color = C.text,
  }) => IconButton(
    tooltip: tip,
    constraints: const BoxConstraints.tightFor(width: 46, height: 50),
    padding: EdgeInsets.zero,
    onPressed: () {
      HapticFeedback.selectionClick();
      onTap();
    },
    icon: Icon(icon, size: 30, color: color),
  );
}

/// Explains the one-time Android permission behind track names.
Future<void> showMusicAccess(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  builder: (ctx) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('SHOW TRACK NAMES'), style: disp(28)),
          const SizedBox(height: 10),
          Text(
            tr(
              'The buttons already work. To see the track, Android asks for "notification access" for Lightweight Baby. The app uses it only for the player and does not read your notifications.',
            ),
            style: const TextStyle(color: C.text2, height: 1.4),
          ),
          const SizedBox(height: 12),
          Text(
            tr(
              'If Android says "Restricted setting": open App info below, tap ⋮ in the top corner → Allow restricted settings, then come back here.',
            ),
            style: const TextStyle(color: C.text2, height: 1.4),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: NowPlaying.instance.openAccessSettings,
              child: Text(tr('Allow notification access')),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: NowPlaying.instance.openAppInfo,
              child: Text(tr('App info')),
            ),
          ),
        ],
      ),
    ),
  ),
);
