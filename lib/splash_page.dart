import 'dart:math' as math;

import 'package:flutter/material.dart';

const String _kSplashLogo = 'file_000000003ec48208af56d581a069948c.png';

class SplashPage extends StatefulWidget {
  final Widget next;

  const SplashPage({super.key, required this.next});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin {
  static const navy = Color(0xFF1B2D42);
  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const muted = Color(0xFF9FB0C2);

  late final AnimationController _controller;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _titleFade;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _subFade;
  late final Animation<Offset> _subSlide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _goNext();
        }
      });

    _logoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.36, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.78, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.45, curve: Curves.easeOutBack),
      ),
    );
    _titleFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.18, 0.52, curve: Curves.easeOut),
    );
    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.18, 0.52, curve: Curves.easeOutCubic),
      ),
    );
    _subFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.30, 0.65, curve: Curves.easeOut),
    );
    _subSlide = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.30, 0.65, curve: Curves.easeOutCubic),
      ),
    );

    _controller.forward();
  }

  void _goNext() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (context, animation, secondaryAnimation) => widget.next,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FadeTransition(
              opacity: _logoFade,
              child: ScaleTransition(
                scale: _logoScale,
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final pulse = 0.5 + 0.5 * math.sin(_controller.value * math.pi * 4);
                    return SizedBox(
                      width: 204,
                      height: 204,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 178,
                            height: 178,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: orange.withOpacity(0.16 + 0.14 * pulse),
                                  blurRadius: 24 + 10 * pulse,
                                  spreadRadius: 2,
                                ),
                                BoxShadow(
                                  color: cyan.withOpacity(0.08 + 0.08 * pulse),
                                  blurRadius: 34,
                                  spreadRadius: 4,
                                ),
                              ],
                            ),
                          ),
                          CustomPaint(
                            size: const Size(198, 198),
                            painter: _SplashRingPainter(
                              progress: _controller.value,
                              orange: orange,
                              cyan: cyan,
                            ),
                          ),
                          child!,
                        ],
                      ),
                    );
                  },
                  child: ClipOval(
                    child: Image.asset(
                      _kSplashLogo,
                      width: 168,
                      height: 168,
                      fit: BoxFit.cover,
                      cacheWidth: 400,
                      errorBuilder: (context, error, stack) => Container(
                        width: 168,
                        height: 168,
                        color: Colors.black,
                        child: const Icon(Icons.bolt, color: orange, size: 80),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            FadeTransition(
              opacity: _titleFade,
              child: SlideTransition(
                position: _titleSlide,
                child: const Text(
                  'ZYVOLT ELECTRICAL',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 3,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            FadeTransition(
              opacity: _subFade,
              child: SlideTransition(
                position: _subSlide,
                child: const Text(
                  'DG CONTROL SYSTEM',
                  style: TextStyle(
                    color: muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 3,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 36),
            SizedBox(
              width: 190,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final v = Curves.easeInOut.transform(_controller.value);
                  return Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.10),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: v.clamp(0.0, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          gradient: const LinearGradient(
                            colors: [orange, Color(0xFFFFC107), cyan],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: orange.withOpacity(0.45),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplashRingPainter extends CustomPainter {
  final double progress;
  final Color orange;
  final Color cyan;

  _SplashRingPainter({
    required this.progress,
    required this.orange,
    required this.cyan,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = Colors.white.withOpacity(0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, radius, trackPaint);

    final startAngle = -math.pi / 2 + progress * math.pi * 2;
    final orangePaint = Paint()
      ..color = orange.withOpacity(0.9)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    canvas.drawArc(rect, startAngle, math.pi * 0.55, false, orangePaint);

    final cyanPaint = Paint()
      ..color = cyan.withOpacity(0.75)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.5;
    canvas.drawArc(rect, startAngle + math.pi, math.pi * 0.35, false, cyanPaint);
  }

  @override
  bool shouldRepaint(covariant _SplashRingPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
