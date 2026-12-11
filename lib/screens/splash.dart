import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = CurvedAnimation(
      parent: _c,
      curve: const Interval(0, 0.45, curve: Curves.easeOutBack),
    );
    final line = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.3, 0.7, curve: Curves.easeOutCubic),
    );
    final text = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.45, 0.9, curve: Curves.easeOut),
    );
    return Scaffold(
      backgroundColor: C.bg,
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.scale(
                scale: 0.6 + 0.4 * logo.value,
                child: Opacity(
                  opacity: logo.value.clamp(0, 1),
                  child: Image.asset('assets/logo_mark.png', width: 168),
                ),
              ),
              const SizedBox(height: 28),
              Container(width: 220 * line.value, height: 3, color: C.red),
              const SizedBox(height: 18),
              Opacity(
                opacity: text.value,
                child: Transform.translate(
                  offset: Offset(0, 16 * (1 - text.value)),
                  child: Column(
                    children: [
                      Text('LIGHTWEIGHT', style: disp(54, spacing: 4)),
                      const SizedBox(height: 2),
                      Text('BABY!', style: disp(54, color: C.red, spacing: 4)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
