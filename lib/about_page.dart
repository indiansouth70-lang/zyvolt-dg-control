import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_theme.dart';
import 'app_updater.dart';

class AboutPage extends StatelessWidget {
  final bool showAppBar;

  const AboutPage({super.key, this.showAppBar = true});

  static const String companyName = 'ZYVOLT ELECTRICAL';
  static const String supportName = 'Souvik Mohanta';
  static const String supportPhone = '8250536952';
  static const String supportWhatsapp = '918250536952';
  static const String supportEmail = 'svkytg@gmail.com';

  void _copy(BuildContext context, String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    showAppSnack(context, '$label copied to clipboard');
  }

  Future<void> _callSupport(BuildContext context) async {
    final uri = Uri(scheme: 'tel', path: '+91$supportPhone');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        _copy(context, 'Phone number', supportPhone);
      }
    } catch (_) {
      if (context.mounted) {
        _copy(context, 'Phone number', supportPhone);
      }
    }
  }

  Future<void> _whatsappSupport(BuildContext context) async {
    final msg = Uri.encodeComponent(
      'Hello ZYVOLT Support, I need assistance with my ZYVOLT DG Controller (App v${AppUpdater.currentVersion}).',
    );
    final uri = Uri.parse('https://wa.me/$supportWhatsapp?text=$msg');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        showAppSnack(context, 'Could not open WhatsApp', isError: true);
      }
    } catch (_) {
      if (context.mounted) {
        showAppSnack(context, 'Could not open WhatsApp', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;

    final body = SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (!showAppBar) ...[
            Text(
              'About & Preferences',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
          ],
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.borderStrong),
                  ),
                  child: const ZyvoltLogoMark(size: 56, radius: 9),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        companyName,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'DG Control System',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: p.surfaceAlt,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: p.borderStrong),
                        ),
                        child: Text(
                          'Version ${AppUpdater.currentVersion} (Build ${AppUpdater.currentBuild})',
                          style: kTabularStyle.copyWith(
                            color: p.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(p, 'DISPLAY APPEARANCE'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: AnimatedBuilder(
              animation: AppThemeController.instance,
              builder: (context, _) {
                final mode = AppThemeController.instance.mode;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Switch between dark control-room theme and high-contrast daylight theme.',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_outlined, size: 16),
                            label: Text('Dark'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_outlined, size: 16),
                            label: Text('Light'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.system,
                            icon: Icon(Icons.brightness_auto_outlined, size: 16),
                            label: Text('Auto'),
                          ),
                        ],
                        selected: {mode},
                        onSelectionChanged: (s) {
                          AppThemeController.instance.setMode(s.first);
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(p, 'TECHNICAL SUPPORT'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.support_agent_outlined,
                        color: p.accent, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      supportName,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(),
                _contactRow(
                  context,
                  p,
                  Icons.phone_outlined,
                  'Phone',
                  '+91 $supportPhone',
                  supportPhone,
                ),
                const Divider(),
                _contactRow(
                  context,
                  p,
                  Icons.mail_outline_rounded,
                  'Email',
                  supportEmail,
                  supportEmail,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _callSupport(context),
                        icon: const Icon(Icons.call_outlined, size: 17),
                        label: const Text('Call'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: p.whatsapp,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _whatsappSupport(context),
                        icon: const Icon(Icons.chat_bubble_outline, size: 17),
                        label: const Text('WhatsApp'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionLabel(p, 'SOFTWARE'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: [
                Icon(Icons.system_update_outlined, color: p.accent, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'App Updates',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Check GitHub releases for latest APK',
                        style: TextStyle(color: p.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => AppUpdater.checkManual(context),
                  child: const Text('Check'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              companyName,
              style: TextStyle(
                color: p.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ],
      ),
    );

    if (!showAppBar) return body;

    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: body,
    );
  }

  Widget _sectionLabel(AppPalette p, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        text,
        style: TextStyle(
          color: p.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
        ),
      ),
    );
  }

  Widget _contactRow(
    BuildContext context,
    AppPalette p,
    IconData icon,
    String label,
    String displayValue,
    String copyValue,
  ) {
    return InkWell(
      onTap: () => _copy(context, label, copyValue),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Icon(icon, color: p.textMuted, size: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    displayValue,
                    style: kTabularStyle.copyWith(
                      color: p.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.copy_outlined, color: p.textMuted, size: 16),
          ],
        ),
      ),
    );
  }
}
