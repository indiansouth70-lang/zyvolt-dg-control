import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/controller_models.dart';
import '../services/app_lock_service.dart';
import '../services/ble_controller_service.dart';
import '../theme/zynvo_theme.dart';
import '../utils/haptics.dart';
import '../widgets/zynvo_brand_widgets.dart';

enum _LogTab { faults, events }

class FaultsScreen extends StatefulWidget {
  final BleControllerService ble;

  const FaultsScreen({super.key, required this.ble});

  @override
  State<FaultsScreen> createState() => _FaultsScreenState();
}

class _FaultsScreenState extends State<FaultsScreen> {
  _LogTab _tab = _LogTab.faults;

  Future<void> _confirmClearLogs() async {
    final p = ZynvoPalette.of(context);
    final faultsOnly = _tab == _LogTab.faults;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ZynvoRadius.card),
          side: BorderSide(color: p.borderStrong),
        ),
        title: Text(
          faultsOnly ? 'Clear Fault Log' : 'Clear Event Log',
          style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
        ),
        content: Text(
          faultsOnly
              ? 'Remove all saved fault records from this phone?'
              : 'Remove all saved event and fault records from this phone?',
          style: p.bodyStyle(size: ZynvoType.sm, color: p.textSec),
        ),
        actions: [
          TextButton(
            onPressed: () {
              ZynvoHaptics.tap();
              Navigator.of(ctx).pop(false);
            },
            child: Text('Cancel', style: p.bodyStyle(color: p.muted)),
          ),
          TextButton(
            onPressed: () {
              ZynvoHaptics.heavy();
              Navigator.of(ctx).pop(true);
            },
            child: Text(
              'Clear',
              style: p.bodyStyle(color: p.danger, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.ble.clearEventLogs(faultsOnly: faultsOnly);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final t = widget.ble.telemetry;
    final items =
        _tab == _LogTab.faults ? widget.ble.faultLogs : widget.ble.events;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Diagnostics',
                style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
              ),
              if (items.isNotEmpty)
                GestureDetector(
                  onTap: _confirmClearLogs,
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      color: p.isDark
                          ? Colors.white.withAlpha(15)
                          : const Color(0xFF121316).withAlpha(15),
                      borderRadius: BorderRadius.circular(ZynvoRadius.control),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 13.5,
                          color: p.textSec,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Clear',
                          style: p.bodyStyle(size: ZynvoType.xs, color: p.textSec),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Active Fault or Healthy Strip
        if (t.faultCode != 0)
          ObsidianChassisCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.danger.withAlpha(30),
                        border: Border.all(color: p.danger.withAlpha(110)),
                      ),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 20,
                        color: p.danger,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.faultName ?? 'Fault #${t.faultCode}',
                            style: p.displayStyle(
                              size: ZynvoType.sm,
                              weight: FontWeight.w600,
                              color: p.danger,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Mains ${t.mainsVoltage}V · DG ${t.dgVoltage}V',
                            style: p.monoStyle(size: ZynvoType.xs, color: p.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: t.connected
                      ? () {
                          ZynvoHaptics.heavy();
                          widget.ble.clearFaults();
                        }
                      : null,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: t.connected ? 1.0 : 0.45,
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: p.danger,
                        borderRadius: BorderRadius.circular(ZynvoRadius.control),
                      ),
                      child: Center(
                        child: Text(
                          'Acknowledge & Clear Fault',
                          style: p.bodyStyle(
                            size: ZynvoType.sm,
                            weight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ObsidianChassisCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.ok.withAlpha(26),
                    border: Border.all(color: p.ok.withAlpha(90)),
                  ),
                  child: Icon(Icons.check_circle_outline_rounded, size: 19, color: p.ok),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'System Normal',
                        style: p.displayStyle(size: ZynvoType.sm, weight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'No active trips',
                        style: p.bodyStyle(size: ZynvoType.xs, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        const SizedBox(height: 12),

        ObsidianSlidingSegment<_LogTab>(
          value: _tab,
          options: [
            SegmentOption(value: _LogTab.faults, label: 'Faults', dotColor: p.danger),
            SegmentOption(value: _LogTab.events, label: 'Events', dotColor: p.info),
          ],
          onChanged: (next) => setState(() => _tab = next),
        ),

        const SizedBox(height: 12),

        if (items.isEmpty)
          ObsidianChassisCard(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            child: Center(
              child: Text(
                _tab == _LogTab.faults ? 'No faults recorded' : 'No events yet',
                style: p.bodyStyle(size: ZynvoType.xs, color: p.muted),
              ),
            ),
          )
        else
          ObsidianChassisCard(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
            child: Column(
              children: List.generate(items.length, (idx) {
                final item = items[idx];
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    border: idx > 0 ? Border(top: BorderSide(color: p.border)) : null,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: item.isFault ? p.danger : p.info,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: p.bodyStyle(size: ZynvoType.sm, weight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.detail,
                              style: p.bodyStyle(size: ZynvoType.xs, color: p.muted),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        item.dateTimeShort,
                        style: p.monoStyle(size: ZynvoType.xs, color: p.muted),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}

class AboutScreen extends StatefulWidget {
  final BleControllerService ble;
  final AppLockService? appLock;

  const AboutScreen({super.key, required this.ble, this.appLock});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String _appVersion = '2.1.0';
  bool _checkingOta = false;
  bool _downloading = false;
  bool _togglingLock = false;
  double _downloadProgress = 0.0;
  OtaUpdateInfo? _otaInfo;
  String? _otaStatusText;
  bool _otaIsError = false;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _appVersion = info.version);
      }
    } catch (_) {}
  }

  Future<void> _checkUpdates() async {
    setState(() {
      _checkingOta = true;
      _otaStatusText = null;
      _otaIsError = false;
    });
    try {
      final info = await widget.ble.checkForOtaUpdate();
      if (!mounted) return;
      setState(() {
        _otaInfo = info;
        _otaIsError = false;
        _otaStatusText = info.updateAvailable
            ? 'v${info.latestVersion} available'
            : 'Up to date (v${info.currentVersion})';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _otaIsError = true;
          _otaStatusText = 'Update check failed — check internet';
        });
      }
    } finally {
      if (mounted) setState(() => _checkingOta = false);
    }
  }

  Future<void> _installUpdate() async {
    final url = _otaInfo?.apkUrl ?? '';
    if (url.isEmpty) return;
    setState(() {
      _downloading = true;
      _downloadProgress = 0;
      _otaIsError = false;
    });
    try {
      await widget.ble.downloadAndInstallApk(
        url,
        expectedSha256: _otaInfo?.sha256 ?? '',
        onProgress: (prog) {
          if (mounted) setState(() => _downloadProgress = prog);
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _otaIsError = true;
          _otaStatusText = 'Download failed: ${e.toString().replaceFirst('Exception: ', '')}';
        });
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _launchUri(String uriStr) async {
    final uri = Uri.parse(uriStr);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      physics: const BouncingScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            'About',
            style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 12),

        // ZYNVO Brand Identity Card
        ObsidianChassisCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: p.isDark ? const Color(0xFF0D1017) : const Color(0xFF121316),
                  borderRadius: BorderRadius.circular(ZynvoRadius.card),
                  border: Border.all(color: p.borderStrong),
                ),
                child: Center(
                  child: ZynvoLogoMark(
                    size: 32,
                    primary: const Color(0xFFF8FAFC),
                    accent: p.accent,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ZYNVO',
                      style: p.displayStyle(
                        size: ZynvoType.lg,
                        weight: FontWeight.w800,
                        letterSpacing: 3.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'DG Control System · v$_appVersion',
                      style: p.monoStyle(size: ZynvoType.xs, color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // OTA Software Update Card
        ObsidianChassisCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'App Update',
                    style: p.displayStyle(size: ZynvoType.sm, weight: FontWeight.w600),
                  ),
                  Text(
                    'v$_appVersion',
                    style: p.monoStyle(size: ZynvoType.xs, color: p.muted),
                  ),
                ],
              ),
              if (_otaStatusText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _otaStatusText!,
                  style: p.bodyStyle(
                    size: ZynvoType.xs,
                    color: _otaIsError
                        ? p.danger
                        : (_otaInfo?.updateAvailable ?? false)
                            ? p.accent
                            : p.ok,
                  ),
                ),
              ],
              if (_otaInfo != null && _otaInfo!.notes.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  _otaInfo!.notes,
                  style: p.bodyStyle(size: ZynvoType.xs, color: p.textSec),
                ),
              ],
              if (_downloading) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(ZynvoRadius.control),
                  child: LinearProgressIndicator(
                    value: _downloadProgress > 0 ? _downloadProgress : null,
                    backgroundColor: p.wellBg,
                    color: p.accent,
                    minHeight: 6,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if ((_otaInfo?.updateAvailable ?? false) && !_downloading)
                GestureDetector(
                  onTap: _installUpdate,
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(ZynvoRadius.control),
                    ),
                    child: Center(
                      child: Text(
                        'Download & Install v${_otaInfo!.latestVersion}',
                        style: p.bodyStyle(
                          size: ZynvoType.sm,
                          weight: FontWeight.w600,
                          color: p.onAccent,
                        ),
                      ),
                    ),
                  ),
                )
              else
                GestureDetector(
                  onTap: (_checkingOta || _downloading) ? null : _checkUpdates,
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: p.isDark
                          ? Colors.white.withAlpha(16)
                          : const Color(0xFF121316).withAlpha(14),
                      borderRadius: BorderRadius.circular(ZynvoRadius.control),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_checkingOta)
                          SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.accent,
                            ),
                          )
                        else
                          Icon(Icons.system_update_rounded, size: 17, color: p.text),
                        const SizedBox(width: 8),
                        Text(
                          _checkingOta ? 'Checking...' : 'Check for Updates',
                          style: p.bodyStyle(size: ZynvoType.sm, weight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),

        if (widget.appLock != null) ...[
          const SizedBox(height: 12),
          AnimatedBuilder(
            animation: widget.appLock!,
            builder: (context, _) {
              final lock = widget.appLock!;
              return ObsidianChassisCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (lock.enabled ? p.ok : p.accent).withAlpha(24),
                        border: Border.all(
                          color: (lock.enabled ? p.ok : p.accent).withAlpha(90),
                        ),
                      ),
                      child: Icon(
                        Icons.fingerprint_rounded,
                        size: 20,
                        color: lock.enabled ? p.ok : p.accent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'App Lock',
                            style: p.displayStyle(
                              size: ZynvoType.sm,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Fingerprint, face or phone PIN',
                            style: p.bodyStyle(size: ZynvoType.xs, color: p.muted),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: _togglingLock
                          ? null
                          : () async {
                              ZynvoHaptics.select();
                              setState(() => _togglingLock = true);
                              final ok = await lock.setEnabled(!lock.enabled);
                              if (!ok) ZynvoHaptics.error();
                              if (mounted) {
                                setState(() => _togglingLock = false);
                              }
                            },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 44,
                        height: 25,
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(ZynvoRadius.control),
                          color: lock.enabled
                              ? p.ok
                              : p.isDark
                                  ? Colors.white.withAlpha(30)
                                  : const Color(0xFF121316).withAlpha(36),
                        ),
                        child: AnimatedAlign(
                          duration: const Duration(milliseconds: 200),
                          alignment: lock.enabled
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],

        const SizedBox(height: 12),

        // Support Contact Card
        ObsidianChassisCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              _ContactRow(
                icon: Icons.person_outline_rounded,
                label: 'Support',
                value: 'Souvik Mohanta',
                showTopBorder: false,
                onTap: null,
              ),
              _ContactRow(
                icon: Icons.phone_outlined,
                label: 'Phone',
                value: '+91 8250536952',
                showTopBorder: true,
                onTap: () => _launchUri('tel:+918250536952'),
              ),
              _ContactRow(
                icon: Icons.mail_outline_rounded,
                label: 'Email',
                value: 'svkytg@gmail.com',
                showTopBorder: true,
                onTap: () => _launchUri('mailto:svkytg@gmail.com'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ContactRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool showTopBorder;
  final VoidCallback? onTap;

  const _ContactRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.showTopBorder,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: showTopBorder ? Border(top: BorderSide(color: p.border)) : null,
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: p.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: p.bodyStyle(size: ZynvoType.xs, color: p.muted)),
                  const SizedBox(height: 1),
                  Text(
                    value,
                    style: p.bodyStyle(size: ZynvoType.sm, weight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right_rounded, size: 18, color: p.muted),
          ],
        ),
      ),
    );
  }
}
