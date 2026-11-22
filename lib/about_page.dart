import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_updater.dart';

const String _kAboutLogo = 'file_000000003ec48208af56d581a069948c.png';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const green = Color(0xFF25D366);
  static const panel = Color(0xFF1B2D42);
  static const muted = Color(0xFF9FB0C2);

  static const String companyName = 'ZYVOLT ELECTRICAL';
  static const String supportName = 'SOUVIK MOHANTA';
  static const String supportPhone = '8250536952';
  static const String supportWhatsapp = '918250536952';
  static const String supportEmail = 'svkytg@gmail.com';

  void _snack(BuildContext context, String text) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _copy(BuildContext context, String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    _snack(context, '$label copied');
  }

  Future<void> _callSupport(BuildContext context) async {
    final uri = Uri(scheme: 'tel', path: '+91$supportPhone');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      _copy(context, 'Phone', supportPhone);
    }
  }

  Future<void> _whatsappSupport(BuildContext context) async {
    final msg = Uri.encodeComponent(
      'Hello ZYVOLT Support, I need help with my ZYVOLT DG Controller (App v${AppUpdater.currentVersion}).',
    );
    final uri = Uri.parse('https://wa.me/$supportWhatsapp?text=$msg');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      _snack(context, 'Could not open WhatsApp');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'ABOUT',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2),
        ),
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
                    border: Border.all(
                      color: orange.withOpacity(.45),
                      width: 2,
                    ),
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
                  const Text(
                    companyName,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'DG CONTROL SYSTEM',
                    style: TextStyle(
                      color: muted,
                      fontSize: 11,
                      letterSpacing: 2.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: orange.withOpacity(.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: orange.withOpacity(.5)),
                    ),
                    child: const Text(
                      'VERSION ${AppUpdater.currentVersion}',
                      style: TextStyle(
                        color: orange,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _FadeSlideIn(
              delayMs: 140,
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
                        Text(
                          'SUPPORT',
                          style: TextStyle(
                            color: muted,
                            fontSize: 11,
                            letterSpacing: 1.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      supportName,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _contactRow(
                      context,
                      Icons.phone_outlined,
                      'Phone',
                      supportPhone,
                    ),
                    _contactRow(
                      context,
                      Icons.email_outlined,
                      'Email',
                      supportEmail,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: orange,
                              side: BorderSide(color: orange.withOpacity(.6)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => _callSupport(context),
                            icon: const Icon(Icons.call, size: 18),
                            label: const Text(
                              'CALL',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: green,
                              foregroundColor: Colors.black,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => _whatsappSupport(context),
                            icon: const Icon(Icons.chat_rounded, size: 18),
                            label: const Text(
                              'WHATSAPP',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            _FadeSlideIn(
              delayMs: 200,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: panel,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: orange.withOpacity(.28)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.system_update, color: orange, size: 22),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'APP UPDATES',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Check for latest ZYVOLT release',
                            style: TextStyle(color: muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: orange,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => AppUpdater.checkManual(context),
                      child: const Text(
                        'CHECK',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Center(
              child: Text(
                'ZYVOLT ELECTRICAL',
                style: TextStyle(
                  color: Color(0xFF6F8296),
                  fontSize: 10,
                  letterSpacing: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contactRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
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
                  Text(
                    label.toUpperCase(),
                    style: const TextStyle(
                      color: muted,
                      fontSize: 9,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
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
