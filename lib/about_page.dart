import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const String _kAboutLogo = 'file_000000003ec48208af56d581a069948c.png';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const panel = Color(0xFF1B2D42);
  static const muted = Color(0xFF9FB0C2);
  static const amber = Color(0xFFFFC857);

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
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
          children: [
            Center(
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
            const SizedBox(height: 16),
            const Center(
              child: Text(companyName, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 2.5)),
            ),
            const SizedBox(height: 4),
            const Center(
              child: Text('DG CONTROL SYSTEM', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 2.5, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 14),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: orange.withOpacity(.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: orange.withOpacity(.5)),
                ),
                child: const Text('VERSION $appVersion', style: TextStyle(color: orange, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
              ),
            ),
            const SizedBox(height: 24),
            Container(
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
                  const SizedBox(height: 4),
                  const Text('Tap a line to copy it.', style: TextStyle(color: muted, fontSize: 10)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: amber.withOpacity(.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: amber.withOpacity(.35)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: amber),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'This version is a demo. The buttons are not connected to real equipment yet. The controller keeps its own safety protections at all times.',
                      style: TextStyle(color: Color(0xFFFFE3A3), fontSize: 11, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Center(
              child: Text('ZYVOLT ELECTRICAL', style: TextStyle(color: Color(0xFF6F8296), fontSize: 9, letterSpacing: 1)),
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
