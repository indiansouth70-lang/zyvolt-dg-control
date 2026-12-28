import 'package:flutter/material.dart';

import '../models/controller_models.dart';
import '../services/ble_controller_service.dart';
import '../theme/zynvo_theme.dart';
import '../utils/haptics.dart';
import '../widgets/power_stage_widgets.dart';
import '../widgets/zynvo_brand_widgets.dart';

class ControlScreen extends StatefulWidget {
  final BleControllerService ble;
  final VoidCallback onOpenFaults;

  const ControlScreen({
    super.key,
    required this.ble,
    required this.onOpenFaults,
  });

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  LoadSource? _manualInspectSource;

  LoadSource _resolveStudioSource(ControllerTelemetry t) {
    if (_manualInspectSource != null) return _manualInspectSource!;
    if (t.loadSource == LoadSource.mains) return LoadSource.mains;
    if (t.loadSource == LoadSource.dg ||
        t.engineState == EngineState.running ||
        t.engineState == EngineState.cranking ||
        t.engineState == EngineState.cooldown) {
      return LoadSource.dg;
    }
    if (t.mainsPresent) return LoadSource.mains;
    return LoadSource.dg;
  }

  Future<void> _confirmReset({
    required String title,
    required String body,
    required VoidCallback onConfirm,
  }) async {
    final p = ZynvoPalette.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ZynvoRadius.card),
          side: BorderSide(color: p.borderStrong),
        ),
        title: Text(title, style: p.displayStyle(size: 16, weight: FontWeight.w600)),
        content: Text(body, style: p.bodyStyle(size: 13, color: p.textSec)),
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
            child: Text('Reset', style: p.bodyStyle(color: p.accent, weight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (confirmed == true) onConfirm();
  }

  Future<bool> _confirmAction({
    required String title,
    required String body,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    final p = ZynvoPalette.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ZynvoRadius.card),
          side: BorderSide(color: p.borderStrong),
        ),
        title: Text(title, style: p.displayStyle(size: 16, weight: FontWeight.w600)),
        content: Text(body, style: p.bodyStyle(size: 13, color: p.textSec)),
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
              confirmLabel,
              style: p.bodyStyle(
                color: destructive ? p.danger : p.accent,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final t = widget.ble.telemetry;
    final isStale = widget.ble.isTelemetryStale;
    final activeSource = _resolveStudioSource(t);

    final engineColor = switch (t.engineState) {
      EngineState.running => p.ok,
      EngineState.cranking => p.warning,
      EngineState.cooldown => p.info,
      EngineState.fault => p.danger,
      EngineState.standby => p.textSec,
      EngineState.offline => p.muted,
    };

    final waveColor = t.loadSource == LoadSource.dg
        ? p.ok
        : t.loadSource == LoadSource.mains
            ? p.info
            : t.dgPresent
                ? p.ok
                : p.info;

    final isRunningOrCranking = t.engineState == EngineState.running ||
        t.engineState == EngineState.cranking;
    final isManual = t.mode == ControlMode.manual;
    final canStart = t.connected &&
        !isStale &&
        isManual &&
        !isRunningOrCranking &&
        t.engineState != EngineState.fault;
    // Allow STOP attempt even if telemetry stalls while engine was running/cranking/cooldown.
    final canStop = t.connected &&
        isManual &&
        (isRunningOrCranking || t.engineState == EngineState.cooldown);

    final isCooldown = t.engineState == EngineState.cooldown;
    final showStopButton = isRunningOrCranking || isCooldown;
    final isActiveOperation = isRunningOrCranking ||
        isCooldown ||
        t.loadSource != LoadSource.none;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 108),
      physics: const BouncingScrollPhysics(),
      children: [
        // Top Telemetry Header: Engine Status + Big Voltage + Live 50Hz AC Wave
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            color: engineColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          t.engineLabel,
                          style: p.bodyStyle(
                            size: 12.5,
                            weight: FontWeight.w500,
                            color: engineColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '${t.primaryVoltage}',
                          style: p.displayStyle(
                            size: 38,
                            weight: FontWeight.w600,
                            color: p.text,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'V',
                          style: p.monoStyle(
                            size: 15,
                            weight: FontWeight.w600,
                            color: p.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    t.loadBannerLabel,
                    style: p.bodyStyle(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: t.faultCode != 0
                          ? p.danger
                          : t.loadSource == LoadSource.dg
                              ? p.ok
                              : t.loadSource == LoadSource.mains
                                  ? p.info
                                  : p.textSec,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LiveAcWaveWidget(
                        active: t.connected && t.hasLiveAc,
                        color: waveColor,
                        width: 42,
                        height: 15,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        t.acStatusLabel,
                        style: p.monoStyle(
                          size: 11,
                          weight: FontWeight.w500,
                          color: p.muted,
                        ),
                      ),
                    ],
                  ),
                  if (t.batteryVoltage != null && t.batteryVoltage! > 0) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Batt ${t.batteryVoltage!.toStringAsFixed(1)}V',
                      style: p.monoStyle(
                        size: 10.5,
                        weight: FontWeight.w500,
                        color: p.textSec,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),

        // Live Telemetry Watchdog Warning (only when connected & no JSON for 10s+)
        if (isStale) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: p.warning.withAlpha(22),
              borderRadius: BorderRadius.circular(ZynvoRadius.card),
              border: Border.all(color: p.warning.withAlpha(110)),
            ),
            child: Row(
              children: [
                Icon(Icons.sensors_off_rounded, color: p.warning, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Controller Not Responding',
                        style: p.bodyStyle(
                          size: 12,
                          weight: FontWeight.w600,
                          color: p.warning,
                        ),
                      ),
                      Text(
                        'No update for ${widget.ble.telemetryAgeSeconds}s — controls locked',
                        style: p.monoStyle(size: 10.2, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],

        // Active Fault Lockout Strip (only shown when faultCode != 0)
        if (t.faultCode != 0) ...[
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () {
              ZynvoHaptics.tap();
              widget.onOpenFaults();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: p.danger.withAlpha(24),
                borderRadius: BorderRadius.circular(ZynvoRadius.card),
                border: Border.all(color: p.danger.withAlpha(115)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: p.danger, size: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.faultName ?? 'Fault #${t.faultCode}',
                          style: p.bodyStyle(
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: p.danger,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'Mains ${t.mainsVoltage}V, DG ${t.dgVoltage}V${widget.ble.lastFaultTimeString != null ? ' (${widget.ble.lastFaultTimeString})' : ''}',
                          style: p.monoStyle(size: 10.2, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: t.connected
                        ? () {
                            ZynvoHaptics.heavy();
                            widget.ble.clearFaults();
                          }
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: p.danger,
                        borderRadius: BorderRadius.circular(ZynvoRadius.nested),
                      ),
                      child: Text(
                        'Reset',
                        style: p.bodyStyle(
                          size: 11,
                          weight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 6),

        // Centerpiece 3D Hardware Stage
        HardwareStudioStage(
          telemetry: t,
          activeSource: activeSource,
        ),

        const SizedBox(height: 4),

        // Animated AMF Contactor Dual-Source Power Flow Bus
        ObsidianPowerFlowBus(
          telemetry: t,
          activeStudioSource: activeSource,
          onSelectSource: (src) => setState(() => _manualInspectSource = src),
        ),

        const SizedBox(height: 12),

        // Gliding Alloy Mode Switch: OFF | Manual | Auto AMF
        ObsidianSlidingSegment<ControlMode>(
          value: t.mode,
          options: [
            SegmentOption(
              value: ControlMode.off,
              label: 'OFF',
              dotColor: p.danger,
            ),
            SegmentOption(
              value: ControlMode.manual,
              label: 'Manual',
              dotColor: p.info,
            ),
            SegmentOption(
              value: ControlMode.auto,
              label: 'Auto AMF',
              dotColor: p.accent,
            ),
          ],
          onChanged: (nextMode) async {
            if (nextMode == t.mode) return;
            if (isStale) {
              ZynvoHaptics.error();
              return;
            }
            if (t.connected && nextMode == ControlMode.off) {
              final ok = await _confirmAction(
                title: 'Turn System OFF?',
                body:
                    'This will open all contactors and stop the engine safely. Continue?',
                confirmLabel: 'Turn OFF',
              );
              if (!ok) return;
            } else if (t.connected && isActiveOperation) {
              final targetLabel =
                  nextMode == ControlMode.manual ? 'Manual' : 'Auto AMF';
              final ok = await _confirmAction(
                title: 'Switch to $targetLabel Mode?',
                body:
                    'The system is currently active (${t.loadBannerLabel}). Switching mode may transfer load or change engine behavior.',
                confirmLabel: 'Switch Mode',
              );
              if (!ok) return;
            }
            setState(() => _manualInspectSource = null);
            await widget.ble.setMode(nextMode);
          },
        ),

        const SizedBox(height: 12),

        // Ignition Dial + ESP32 NVS Runtime & Service Deck
        ObsidianChassisCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              // Left: ESP32 Runtime
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Runtime',
                      style: p.bodyStyle(size: 11, color: p.muted),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      t.runtimeFormatted,
                      style: p.monoStyle(
                        size: 14,
                        weight: FontWeight.w700,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: t.connected
                          ? () => _confirmReset(
                                title: 'Reset Runtime Log',
                                body: 'Clear total DG runtime stored on controller?',
                                onConfirm: () => widget.ble.resetRuntimeCounter(),
                              )
                          : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.refresh_rounded,
                            size: 12,
                            color: t.connected ? p.accent : p.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Reset',
                            style: p.bodyStyle(
                              size: 11,
                              weight: FontWeight.w600,
                              color: t.connected ? p.accent : p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Center: Tactile Push-to-Start / Push-to-Stop Ignition Dial
              ObsidianIgnitionButton(
                label: showStopButton ? 'STOP' : 'START',
                icon: showStopButton
                    ? Icons.stop_rounded
                    : Icons.power_settings_new_rounded,
                signalColor: showStopButton ? p.danger : p.ok,
                enabled: showStopButton ? canStop : canStart,
                onPressed: () {
                  if (showStopButton) {
                    widget.ble.stopDg();
                  } else {
                    widget.ble.startDg();
                  }
                },
              ),

              // Right: ESP32 Service Remaining
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Service',
                      style: p.bodyStyle(size: 11, color: p.muted),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${t.serviceRemainingHours}h left',
                      style: p.monoStyle(
                        size: 14,
                        weight: FontWeight.w700,
                        color: t.isServiceDue ? p.warning : p.text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: t.connected
                          ? () => _confirmReset(
                                title: 'Reset Service Timer',
                                body:
                                    'Mark oil & filter service complete on controller (${t.serviceIntervalHours}h)?',
                                onConfirm: () => widget.ble.resetServiceCounter(),
                              )
                          : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.refresh_rounded,
                            size: 12,
                            color: t.connected ? p.info : p.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Reset',
                            style: p.bodyStyle(
                              size: 11,
                              weight: FontWeight.w600,
                              color: t.connected ? p.info : p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Manual Mode Contactor Controls (Only shown in Manual mode)
        if (isManual) ...[
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final mainsActive = t.loadSource == LoadSource.mains;
              final dgActive = t.loadSource == LoadSource.dg;

              final mainsBlockedReason = !t.connected
                  ? 'Offline'
                  : isStale
                      ? 'Stale data'
                      : t.faultCode != 0
                          ? 'Fault active'
                          : dgActive
                              ? 'DG ON — open first'
                              : !t.mainsPresent
                                  ? 'Mains absent'
                                  : null;

              final dgBlockedReason = !t.connected
                  ? 'Offline'
                  : isStale
                      ? 'Stale data'
                      : t.faultCode != 0
                          ? 'Fault active'
                          : mainsActive
                              ? 'Mains ON — open first'
                              : t.engineState != EngineState.running
                                  ? 'Start DG first'
                                  : !t.dgPresent
                                      ? 'DG output low'
                                      : null;

              return Row(
                children: [
                  Expanded(
                    child: _ManualContactorButton(
                      label: 'Mains Load',
                      subtitle: mainsActive
                          ? 'ON — ${t.mainsVoltage}V'
                          : (mainsBlockedReason ?? 'Ready (${t.mainsVoltage}V)'),
                      active: mainsActive,
                      enabled: mainsBlockedReason == null,
                      accentColor: p.info,
                      onTap: () async {
                        final turnOn = !mainsActive;
                        final ok = await _confirmAction(
                          title: turnOn
                              ? 'Connect Mains Load?'
                              : 'Disconnect Mains Load?',
                          body: turnOn
                              ? 'Close Mains contactor and feed load at ${t.mainsVoltage}V?'
                              : 'Open Mains contactor and drop load power?',
                          confirmLabel: turnOn ? 'Connect' : 'Disconnect',
                          destructive: !turnOn,
                        );
                        if (!ok) return;
                        await widget.ble.toggleMainsContactor(turnOn);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ManualContactorButton(
                      label: 'DG Load',
                      subtitle: dgActive
                          ? 'ON — ${t.dgVoltage}V'
                          : (dgBlockedReason ?? 'Ready (${t.dgVoltage}V)'),
                      active: dgActive,
                      enabled: dgBlockedReason == null,
                      accentColor: p.ok,
                      onTap: () async {
                        final turnOn = !dgActive;
                        final ok = await _confirmAction(
                          title: turnOn
                              ? 'Connect DG Load?'
                              : 'Disconnect DG Load?',
                          body: turnOn
                              ? 'Close DG contactor and feed load at ${t.dgVoltage}V?'
                              : 'Open DG contactor and drop load power?',
                          confirmLabel: turnOn ? 'Connect' : 'Disconnect',
                          destructive: !turnOn,
                        );
                        if (!ok) return;
                        await widget.ble.toggleDgContactor(turnOn);
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _ManualContactorButton extends StatelessWidget {
  final String label;
  final String subtitle;
  final bool active;
  final bool enabled;
  final Color accentColor;
  final VoidCallback onTap;

  const _ManualContactorButton({
    required this.label,
    required this.subtitle,
    required this.active,
    required this.enabled,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: enabled ? 1.0 : 0.48,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ZynvoRadius.control),
            color: p.surface,
            border: Border.all(
              color: active ? accentColor : p.border,
              width: active ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: p.bodyStyle(
                        size: 12.5,
                        weight: FontWeight.w600,
                        color: active ? accentColor : p.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: p.monoStyle(
                        size: 9.8,
                        weight: FontWeight.w500,
                        color: active ? accentColor : p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: active ? accentColor : p.borderStrong,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
