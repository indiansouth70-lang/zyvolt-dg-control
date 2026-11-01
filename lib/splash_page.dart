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
  static const muted = Color(0xFF9FB0C2);

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    )
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _goNext();
        }
      })
      ..forward();
  }

  void _goNext() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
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
            ClipOval(
              child: Image.asset(
                _kSplashLogo,
                width: 170,
                height: 170,
                fit: BoxFit.cover,
                cacheWidth: 400,
                errorBuilder: (context, error, stack) => Container(
                  width: 170,
                  height: 170,
                  color: Colors.black,
                  child: const Icon(Icons.bolt, color: orange, size: 80),
                ),
              ),
            ),
            const SizedBox(height: 28),
            const Text(
              'ZYVOLT ELECTRICAL',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'DG CONTROL SYSTEM',
              style: TextStyle(
                color: muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(height: 36),
            SizedBox(
              width: 180,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: _controller.value,
                      minHeight: 4,
                      backgroundColor: Colors.white.withOpacity(.12),
                      valueColor: const AlwaysStoppedAnimation<Color>(orange),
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
