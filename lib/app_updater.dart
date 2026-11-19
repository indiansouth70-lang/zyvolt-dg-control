import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class AppUpdater {
  static const int currentBuild = 1;
  static const String currentVersion = '1.0.0';
  static const String versionUrl =
      'https://raw.githubusercontent.com/indiansouth70-lang/zyvolt-updates/main/version.json';

  static bool _checkedThisSession = false;

  static Future<void> checkOnStartup(BuildContext context) async {
    if (_checkedThisSession) return;
    _checkedThisSession = true;

    await Future<void>.delayed(const Duration(seconds: 2));

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final uri = Uri.parse(
        '$versionUrl?t=${DateTime.now().millisecondsSinceEpoch}',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return;

      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return;

      final int remoteBuild =
          (decoded['build'] is num) ? (decoded['build'] as num).toInt() : 0;
      final String remoteVersion =
          (decoded['version'] ?? '').toString().trim();
      final String apkUrl = (decoded['apk_url'] ?? '').toString().trim();
      final String notes = (decoded['notes'] ?? '').toString().trim();

      if (remoteBuild <= currentBuild || apkUrl.isEmpty) return;
      if (!context.mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: const Color(0xFF16283D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFF284360)),
          ),
          title: const Row(
            children: [
              Icon(Icons.system_update, color: Color(0xFFFF9800)),
              SizedBox(width: 10),
              Text(
                'UPDATE AVAILABLE',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'New version v$remoteVersion is available.\n'
                '(Installed: v$currentVersion)',
                style: const TextStyle(fontSize: 13.5, height: 1.4),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  notes,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF8AA2BE),
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text(
                'LATER',
                style: TextStyle(color: Color(0xFF8AA2BE)),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF9800),
                foregroundColor: Colors.black,
              ),
              onPressed: () async {
                Navigator.of(dialogCtx).pop();
                final downloadUri = Uri.tryParse(apkUrl);
                if (downloadUri != null) {
                  await launchUrl(
                    downloadUri,
                    mode: LaunchMode.externalApplication,
                  );
                }
              },
              child: const Text(
                'UPDATE NOW',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
    } catch (_) {
      // Offline or unreachable — stay silent so Bluetooth control works normally
    } finally {
      client.close(force: true);
    }
  }
}
