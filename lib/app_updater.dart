import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class AppUpdater {
  static const int currentBuild = 4;
  static const String currentVersion = '1.2.1';
  static const String versionUrl =
      'https://raw.githubusercontent.com/indiansouth70-lang/zyvolt-updates/main/version.json';

  static const String _trustedHost = 'github.com';
  static const String _trustedPathPrefix =
      '/indiansouth70-lang/zyvolt-updates/releases/';

  static bool _checkedThisSession = false;

  static bool _isTrustedApkUri(Uri? uri) {
    if (uri == null) return false;
    if (uri.scheme != 'https') return false;
    if (uri.userInfo.isNotEmpty) return false;
    if (uri.host.toLowerCase() != _trustedHost) return false;
    if (!uri.path.startsWith(_trustedPathPrefix)) return false;
    return true;
  }

  static Future<void> checkOnStartup(BuildContext context) async {
    if (_checkedThisSession) return;
    _checkedThisSession = true;

    await Future<void>.delayed(const Duration(seconds: 2));
    if (!context.mounted) return;
    await _runCheck(context, manual: false);
  }

  static Future<void> checkManual(BuildContext context) async {
    await _runCheck(context, manual: true);
  }

  static Future<void> _runCheck(
    BuildContext context, {
    required bool manual,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    if (manual) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Checking for updates...'),
          duration: Duration(seconds: 2),
        ),
      );
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final uri = Uri.parse(
        '$versionUrl?t=${DateTime.now().millisecondsSinceEpoch}',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) {
        if (manual && context.mounted) {
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(
            const SnackBar(content: Text('Could not reach update server.')),
          );
        }
        return;
      }

      final chunks = <int>[];
      await for (final chunk in res.timeout(const Duration(seconds: 6))) {
        chunks.addAll(chunk);
        if (chunks.length > 65536) {
          return;
        }
      }

      final body = utf8.decode(chunks);
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return;

      final int remoteBuild =
          (decoded['build'] is num) ? (decoded['build'] as num).toInt() : 0;
      final String remoteVersion =
          (decoded['version'] ?? '').toString().trim();
      final String apkUrl = (decoded['apk_url'] ?? '').toString().trim();
      final String notes = (decoded['notes'] ?? '').toString().trim();
      final bool force = decoded['force'] == true;

      final downloadUri = Uri.tryParse(apkUrl);
      if (remoteBuild <= currentBuild || !_isTrustedApkUri(downloadUri)) {
        if (manual && context.mounted) {
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(
            const SnackBar(
              content: Text('You are on the latest version (v$currentVersion).'),
            ),
          );
        }
        return;
      }

      if (!context.mounted) return;
      messenger.hideCurrentSnackBar();

      await showDialog<void>(
        context: context,
        barrierDismissible: !force,
        builder: (dialogCtx) => PopScope(
          canPop: !force,
          child: AlertDialog(
            backgroundColor: const Color(0xFF16283D),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: force
                    ? const Color(0xFFFF5252)
                    : const Color(0xFF284360),
              ),
            ),
            title: Row(
              children: [
                Icon(
                  force ? Icons.priority_high_rounded : Icons.system_update,
                  color: force
                      ? const Color(0xFFFF5252)
                      : const Color(0xFFFF9800),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    force ? 'UPDATE REQUIRED' : 'UPDATE AVAILABLE',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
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
                if (force) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'This is a critical update. Please update to continue.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFFFF8A80),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              if (!force)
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
                  if (!force) Navigator.of(dialogCtx).pop();
                  if (_isTrustedApkUri(downloadUri)) {
                    await launchUrl(
                      downloadUri!,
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
        ),
      );
    } catch (_) {
      if (manual && context.mounted) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(
            content: Text('No internet connection. Try again when online.'),
          ),
        );
      }
    } finally {
      client.close(force: true);
    }
  }
}
