import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class AppUpdater {
  // Protibar notun APK release korar somoy ei 2-ta barabe (e.g. 2 & '1.0.1')
  static const int kAppVersionCode = 1;
  static const String kAppVersionName = '1.0.0';

  // Tomar public update repo-r version.json link
  static const String kVersionJsonUrl =
      'https://raw.githubusercontent.com/indiansouth70-lang/zyvolt-updates/main/version.json';

  static bool _checkedThisSession = false;

  static Future<void> checkOnStartup(BuildContext context) async {
    if (_checkedThisSession) return;
    _checkedThisSession = true;
    await checkForUpdate(context, showNoUpdateToast: false);
  }

  static Future<void> checkForUpdate(
    BuildContext context, {
    bool showNoUpdateToast = false,
  }) async {
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final ts = DateTime.now().millisecondsSinceEpoch;
      final req = await client
          .getUrl(Uri.parse('$kVersionJsonUrl?t=$ts'))
          .timeout(const Duration(seconds: 6));
      final res = await req.close().timeout(const Duration(seconds: 6));

      if (res.statusCode != 200) return;

      final body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 6));
      final Map<String, dynamic> data =
          jsonDecode(body) as Map<String, dynamic>;

      final int remoteCode = (data['versionCode'] is num)
          ? (data['versionCode'] as num).toInt()
          : 0;
      final String remoteName = (data['versionName'] ?? '').toString().trim();
      final String apkUrl = (data['apkUrl'] ?? '').toString().trim();
      final String notes = (data['notes'] ?? '').toString().trim();
      final bool forceUpdate = data['forceUpdate'] == true;

      if (!context.mounted) return;

      if (remoteCode > kAppVersionCode && apkUrl.startsWith('https://')) {
        await _showUpdateDialog(
          context,
          remoteName: remoteName.isEmpty ? 'v$remoteCode' : remoteName,
          apkUrl: apkUrl,
          notes: notes,
          forceUpdate: forceUpdate,
        );
      } else if (showNoUpdateToast) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You are on the latest version ($kAppVersionName)'),
            backgroundColor: Color(0xFF1B2D42),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      // Offline thakle ba net na thakle silently ignore korbe (BLE normal cholbe)
    } finally {
      client?.close(force: true);
    }
  }

  static Future<void> _showUpdateDialog(
    BuildContext context, {
    required String remoteName,
    required String apkUrl,
    required String notes,
    required bool forceUpdate,
  }) async {
    const orange = Color(0xFFFF9800);
    const cyan = Color(0xFF10B8D0);
    const panel = Color(0xFF1B2D42);
    const muted = Color(0xFF9FB0C2);

    await showDialog<void>(
      context: context,
      barrierDismissible: !forceUpdate,
      builder: (ctx) => PopScope(
        canPop: !forceUpdate,
        child: AlertDialog(
          backgroundColor: panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: orange.withOpacity(.45)),
          ),
          title: const Row(
            children: [
              Icon(Icons.system_update_alt, color: orange),
              SizedBox(width: 10),
              Text(
                'UPDATE AVAILABLE',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'New version $remoteName is ready (Installed: $kAppVersionName).',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F1B29),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    notes,
                    style: const TextStyle(color: muted, fontSize: 12, height: 1.4),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              const Text(
                'Tap UPDATE NOW to download and install the latest ZYVOLT APK.',
                style: TextStyle(color: cyan, fontSize: 11),
              ),
            ],
          ),
          actions: [
            if (!forceUpdate)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('LATER'),
              ),
            FilledButton.icon(
              onPressed: () async {
                final uri = Uri.parse(apkUrl);
                await launchUrl(uri, mode: LaunchMode.externalApplication);
                if (!forceUpdate && ctx.mounted) {
                  Navigator.pop(ctx);
                }
              },
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('UPDATE NOW'),
              style: FilledButton.styleFrom(
                backgroundColor: orange,
                foregroundColor: Colors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
