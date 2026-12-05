import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_theme.dart';

class AppUpdater {
  static const int currentBuild = 3;
  static const String currentVersion = '1.2.0';
  static const String versionUrl =
      'https://raw.githubusercontent.com/indiansouth70-lang/zyvolt-updates/main/version.json';

  static const String _trustedHost = 'github.com';
  static const String _trustedPathPrefix =
      '/indiansouth70-lang/zyvolt-updates/releases/';

  static bool _checkedThisSession = false;
  static bool _checking = false;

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

  static Future<void> _openDownload(BuildContext context, Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        await Clipboard.setData(ClipboardData(text: uri.toString()));
        if (context.mounted) {
          showAppSnack(
            context,
            'Browser unavailable — download link copied',
            isError: true,
          );
        }
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: uri.toString()));
      if (context.mounted) {
        showAppSnack(
          context,
          'Could not open browser — link copied',
          isError: true,
        );
      }
    }
  }

  static Future<void> _runCheck(
    BuildContext context, {
    required bool manual,
  }) async {
    if (_checking) return;
    _checking = true;

    if (manual && context.mounted) {
      showAppSnack(context, 'Checking for updates...', seconds: 2);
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
          showAppSnack(
            context,
            'Could not reach update server',
            isError: true,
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
          showAppSnack(
            context,
            'Up to date (v$currentVersion)',
          );
        }
        return;
      }

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).clearSnackBars();

      final p = context.pal;
      await showDialog<void>(
        context: context,
        barrierDismissible: !force,
        builder: (dialogCtx) => PopScope(
          canPop: !force,
          child: AlertDialog(
            backgroundColor: p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: force ? p.danger : p.borderStrong,
              ),
            ),
            title: Row(
              children: [
                Icon(
                  force
                      ? Icons.priority_high_rounded
                      : Icons.system_update_outlined,
                  color: force ? p.danger : p.accent,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    force ? 'Update Required' : 'Update Available',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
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
                  'Version $remoteVersion is ready (installed: v$currentVersion).',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: p.surfaceAlt,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.border),
                    ),
                    child: Text(
                      notes,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: p.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
                if (force) ...[
                  const SizedBox(height: 10),
                  Text(
                    'This critical update is required before continuing.',
                    style: TextStyle(
                      fontSize: 12,
                      color: p.danger,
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
                  child: Text(
                    'Later',
                    style: TextStyle(color: p.textMuted),
                  ),
                ),
              FilledButton(
                onPressed: () async {
                  if (!force) Navigator.of(dialogCtx).pop();
                  if (_isTrustedApkUri(downloadUri)) {
                    await _openDownload(context, downloadUri!);
                  }
                },
                child: const Text('Update Now'),
              ),
            ],
          ),
        ),
      );
    } catch (_) {
      if (manual && context.mounted) {
        showAppSnack(
          context,
          'No internet connection — try again online',
          isError: true,
        );
      }
    } finally {
      _checking = false;
      client.close(force: true);
    }
  }
}
