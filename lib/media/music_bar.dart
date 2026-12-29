import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'now_playing.dart';

/// Slim player strip on the workout screen: previous, play / pause, next. Controls whatever app plays on the phone.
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
                    onTap: _openPlayer,
                    child: Row(
                      children: [
                        const SizedBox(width: 7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: const ColoredBox(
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
                                tr('Music'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                tr('Tap to open YouTube Music'),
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
                  np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  np.playing ? tr('Pause') : tr('Play'),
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
