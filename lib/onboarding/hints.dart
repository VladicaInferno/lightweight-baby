import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../store.dart';
import '../theme.dart';

/// One-time tips. Each has an id; once dismissed it is remembered in
/// settings.seenHints and never shown again (Settings → "Show tips again"
/// clears the list).
class Hints {
  static const train = 'train';
  static const workout = 'workout';
  static const progress = 'progress';
  static const food = 'food';
  static const body = 'body';
  static const plans = 'plans';
  static const settings = 'settings';

  static bool seen(String id) =>
      AppStore.instance.settings.seenHints.contains(id);

  static void dismiss(String id) {
    final s = AppStore.instance.settings;
    if (s.seenHints.contains(id)) return;
    s.seenHints = [...s.seenHints, id];
    AppStore.instance.changed();
  }

  static void resetAll() {
    AppStore.instance.settings.seenHints = [];
    AppStore.instance.changed();
  }
}

/// A dismissible tip card shown at the top of a screen until "Got it".
class HintCard extends StatelessWidget {
  final String id;
  final IconData icon;
  final String title;
  final String text;
  final EdgeInsets margin;
  const HintCard({
    super.key,
    required this.id,
    required this.icon,
    required this.title,
    required this.text,
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  @override
  Widget build(BuildContext context) {
    if (Hints.seen(id)) return const SizedBox.shrink();
    return Padding(
      padding: margin,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1A0605),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: C.red.withValues(alpha: 0.55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(icon, color: C.red, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${tr('TIP')} · ${title.toUpperCase()}',
                        style: disp(18, spacing: 1.2),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        text,
                        style: const TextStyle(
                          color: C.text2,
                          fontSize: 13.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Hints.dismiss(id),
                child: Text(tr('Got it')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows a one-time bottom sheet with a few explained points
/// (used where a card would get in the way, e.g. the workout screen).
Future<void> showHintSheet(
  BuildContext context, {
  required String id,
  required String title,
  required List<(IconData, String)> points,
}) async {
  if (Hints.seen(id)) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: C.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(), style: disp(28, spacing: 1.5)),
            const SizedBox(height: 14),
            for (final (icon, text) in points)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: C.red, size: 24),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        text,
                        style: const TextStyle(
                          color: C.text,
                          fontSize: 15,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(tr('Got it')),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  Hints.dismiss(id);
}
