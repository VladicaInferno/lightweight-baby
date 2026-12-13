import 'package:material_ui/material_ui.dart';

/// Muscular torso (front view: delts, chest, abs, V-taper) for the Body tab.
/// Drawn in code so it matches the Material icons it sits next to: it takes
/// its size and color from the surrounding [IconTheme]. [filled] is the
/// selected state, like the filled variants of Material icons.
class TorsoIcon extends StatelessWidget {
  const TorsoIcon({super.key, this.filled = false, this.size, this.color});
  final bool filled;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    return SizedBox(
      width: s,
      height: s,
      child: CustomPaint(
        painter: _TorsoPainter(
          color: color ?? theme.color ?? const Color(0xFFFFFFFF),
          filled: filled,
        ),
      ),
    );
  }
}

class _TorsoPainter extends CustomPainter {
  _TorsoPainter({required this.color, required this.filled});
  final Color color;
  final bool filled;

  /// Outline on a 24×24 grid, left half; the right half is mirrored.
  static Path _outline() {
    final p = Path()
      ..moveTo(9.6, 3.2) // neck, left
      ..quadraticBezierTo(8.4, 5.0, 5.6, 5.6) // trap
      ..cubicTo(2.6, 6.0, 1.6, 8.6, 2.4, 11.2) // deltoid
      ..quadraticBezierTo(3.4, 11.6, 4.6, 11.0) // armpit
      ..cubicTo(5.8, 14.0, 8.2, 16.6, 8.6, 21.0) // lat to waist
      ..lineTo(15.4, 21.0)
      ..cubicTo(15.8, 16.6, 18.2, 14.0, 19.4, 11.0)
      ..quadraticBezierTo(20.6, 11.6, 21.6, 11.2)
      ..cubicTo(22.4, 8.6, 21.4, 6.0, 18.4, 5.6)
      ..quadraticBezierTo(15.6, 5.0, 14.4, 3.2)
      ..close();
    return p;
  }

  /// Muscle separations: chest, the line down the middle, abs.
  static Path _details() => Path()
    // pecs
    ..moveTo(5.6, 9.0)
    ..cubicTo(6.8, 12.6, 10.2, 12.8, 12.0, 11.4)
    ..cubicTo(13.8, 12.8, 17.2, 12.6, 18.4, 9.0)
    // collarbones
    ..moveTo(8.2, 7.0)
    ..quadraticBezierTo(10.2, 7.8, 12.0, 7.4)
    ..quadraticBezierTo(13.8, 7.8, 15.8, 7.0)
    // centre line
    ..moveTo(12.0, 11.4)
    ..lineTo(12.0, 19.6)
    // abs
    ..moveTo(9.7, 14.4)
    ..quadraticBezierTo(12.0, 15.0, 14.3, 14.4)
    ..moveTo(10.0, 17.2)
    ..quadraticBezierTo(12.0, 17.7, 14.0, 17.2);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    final outline = _outline();
    if (filled) {
      // own layer, so the cut-out lines do not punch through what is behind
      canvas.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
      canvas.drawPath(outline, Paint()..color = color);
      canvas.drawPath(outline, stroke);
      // details cut out of the filled shape
      canvas.drawPath(
        _details(),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.round
          ..blendMode = BlendMode.clear,
      );
      canvas.restore();
    } else {
      canvas.drawPath(outline, stroke);
      canvas.drawPath(_details(), stroke..strokeWidth = 1.3);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TorsoPainter old) =>
      old.color != color || old.filled != filled;
}
