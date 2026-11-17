import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const String _kAboutLogo = 'file_000000003ec48208af56d581a069948c.png';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const panel = Color(0xFF1B2D42);
  static const muted = Color(0xFF9FB0C2);

  static const String companyName = 'ZYVOLT ELECTRICAL';
  static const String appVersion = '1.0.0';
  static const String supportName = 'SOUVIK MOHANTA';
  static const String supportPhone = '8250536952';
  static const String supportEmail = 'svkytg@gmail.com';

  void _copy(BuildContext context, String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '$label copied',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ABOUT', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
        backgroundColor: const Color(0xFF0F1B29),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 24),
          children: [
            _FadeSlideIn(
              delayMs: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: orange.withOpacity(.45), width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: orange.withOpacity(.18),
                        blurRadius: 22,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      _kAboutLogo,
                      width: 120,
                      height: 120,
                      fit: BoxFit.cover,
                      cacheWidth: 300,
                      errorBuilder: (context, error, stack) => Container(
                        width: 120,
                        height: 120,
                        color: panel,
                        child: const Icon(Icons.bolt, color: orange, size: 60),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            _FadeSlideIn(
              delayMs: 80,
              child: Column(
                children: [
                  const Text(companyName, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 2.5)),
                  const SizedBox(height: 4),
                  const Text('DG CONTROL SYSTEM', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 2.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: orange.withOpacity(.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: orange.withOpacity(.5)),
                    ),
                    child: const Text('VERSION $appVersion', style: TextStyle(color: orange, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            _FadeSlideIn(
              delayMs: 160,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: panel,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: cyan.withOpacity(.30)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.support_agent, color: cyan, size: 20),
                        SizedBox(width: 9),
                        Text('SUPPORT', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(supportName, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    const SizedBox(height: 6),
                    _contactRow(context, Icons.phone_outlined, 'Phone', supportPhone),
                    _contactRow(context, Icons.email_outlined, 'Email', supportEmail),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Center(
              child: Text('ZYVOLT ELECTRICAL', style: TextStyle(color: Color(0xFF6F8296), fontSize: 10, letterSpacing: 1.5)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contactRow(BuildContext context, IconData icon, String label, String value) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _copy(context, label, value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Icon(icon, color: orange, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label.toUpperCase(), style: const TextStyle(color: muted, fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const Icon(Icons.copy, color: muted, size: 16),
          ],
        ),
      ),
    );
  }
}

class _FadeSlideIn extends StatelessWidget {
  final int delayMs;
  final Widget child;

  const _FadeSlideIn({required this.delayMs, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 360 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, v, c) {
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - v)),
            child: c,
          ),
        );
      },
      child: child,
    );
  }
}
