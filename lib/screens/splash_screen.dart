import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/zynvo_theme.dart';
import '../widgets/zynvo_brand_widgets.dart';

class SplashScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const SplashScreen({super.key, required this.onComplete});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Timer? _exitTimer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward();

    _exitTimer = Timer(const Duration(milliseconds: 1650), () {
      if (mounted) widget.onComplete();
    });
  }

  @override
  void dispose() {
    _exitTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  double _easeInterval(double t, double start, double end) {
    final raw = ((t - start) / (end - start)).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(raw);
  }

  @override
  Widget build(BuildContext context) {
    // Opening screen is always bright regardless of dark/light theme preference.
    const p = ZynvoPalette.light;
    const brightBg = Color(0xFFFFFFFF);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: brightBg,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: brightBg,
        body: SafeArea(
          child: Center(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) {
                final t = _ctrl.value;
                final markReveal = _easeInterval(t, 0.0, 0.45);
                final lineSweep = _easeInterval(t, 0.20, 0.72);
                final wordReveal = _easeInterval(t, 0.28, 0.78);
                final subReveal = _easeInterval(t, 0.42, 0.92);

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Opacity(
                    opacity: markReveal,
                    child: Transform.scale(
                      scale: 0.92 + (0.08 * markReveal),
                      child: SizedBox(
                        width: 82,
                        height: 82,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 82,
                              height: 82,
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(ZynvoRadius.card),
                                border: Border.all(
                                  color: p.borderStrong,
                                  width: 1.4,
                                ),
                              ),
                              child: Center(
                                child: Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: p.isDark
                                        ? const Color(0xFF111418)
                                        : const Color(0xFF171B20),
                                    borderRadius: BorderRadius.circular(ZynvoRadius.control),
                                    border: Border.all(
                                      color: p.borderStrong,
                                      width: 1,
                                    ),
                                  ),
                                  child: Center(
                                    child: ZynvoLogoMark(
                                      size: 30,
                                      primary: const Color(0xFFF8FAFC),
                                      accent: p.accent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _CornerTicksPainter(color: p.accent),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Precision hairline divider sweep
                  Opacity(
                    opacity: lineSweep,
                    child: Container(
                      width: 72 * lineSweep,
                      height: 2,
                      decoration: BoxDecoration(
                        color: p.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ZYNVO wordmark + subtitle
                  Opacity(
                    opacity: wordReveal,
                    child: Transform.translate(
                      offset: Offset(0, (1.0 - wordReveal) * 10),
                      child: Column(
                        children: [
                          Text(
                            'ZYNVO',
                            style: p.displayStyle(
                              size: ZynvoType.hero,
                              weight: FontWeight.w800,
                              color: p.text,
                              letterSpacing: 3.0,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Opacity(
                            opacity: subReveal,
                            child: Text(
                              'DG CONTROL SYSTEM',
                              style: p.monoStyle(
                                size: ZynvoType.xs,
                                weight: FontWeight.w600,
                                color: p.muted,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
    );
  }
}

class _CornerTicksPainter extends CustomPainter {
  final Color color;
  const _CornerTicksPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const r = 22.0;
    const len = 12.0;

    // Top-left corner arc
    final tl = Path()
      ..moveTo(0, len + 6)
      ..lineTo(0, r)
      ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
      ..lineTo(len + 6, 0);
    canvas.drawPath(tl, paint);

    // Bottom-right corner arc
    final br = Path()
      ..moveTo(size.width, size.height - len - 6)
      ..lineTo(size.width, size.height - r)
      ..arcToPoint(
        Offset(size.width - r, size.height),
        radius: const Radius.circular(r),
      )
      ..lineTo(size.width - len - 6, size.height);
    canvas.drawPath(br, paint);
  }

  @override
  bool shouldRepaint(covariant _CornerTicksPainter oldDelegate) =>
      oldDelegate.color != color;
}
