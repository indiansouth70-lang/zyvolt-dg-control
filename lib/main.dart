import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'about_page.dart';
import 'app_theme.dart';
import 'ble_link.dart';
import 'controller_list_page.dart';
import 'controllers.dart';
import 'dg_history.dart';
import 'faults_page.dart';
import 'settings_page.dart';
import 'splash_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    AppThemeController.instance.load(),
    loadControllers(),
  ]);
  runApp(const ZyvoltApp());
}

class ZyvoltApp extends StatelessWidget {
  const ZyvoltApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppThemeController.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'ZYVOLT DG Control',
          debugShowCheckedModeBanner: false,
          theme: AppThemes.light(),
          darkTheme: AppThemes.dark(),
          themeMode: AppThemeController.instance.mode,
          home: SplashPage(
            next: ControllerListPage(
              controllerBuilder: (info) => RootShell(controller: info),
            ),
          ),
        );
      },
    );
  }
}

class RootShell extends StatefulWidget {
  final ControllerInfo controller;

  const RootShell({super.key, required this.controller});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  late final BleLink _ble;
  Timer? _runHourTimer;
  int _tabIndex = 0;

  // Previous telemetry state for clean edge-triggered event & fault logging
  bool _hasPrevTelemetry = false;
  int _prevFaultCode = 0;
  String _prevEngineState = 'OFF';
  String _prevMode = '';
  bool _prevMainsPresent = true;

  String get _id => widget.controller.id;
  String get _name => widget.controller.name;

  @override
  void initState() {
    super.initState();
    _ble = BleLink(_name, pairPassword: widget.controller.code);
    _ble.addListener(_onTelemetryUpdate);

    ensureHistoryLoaded(_id);
    DgHistoryStore.loadEvents(_id, legacyName: _name);
    DgHistoryStore.loadServiceStats(_id, legacyName: _name);

    _ble.connect();

    _runHourTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_ble.connected && _ble.hasTelemetry && _ble.isDgRunning) {
        DgHistoryStore.addRunSeconds(_id, 15);
      }
    });
  }

  void _onTelemetryUpdate() {
    if (!_ble.hasTelemetry) return;

    final int fc = _ble.faultCode;
    final String eng = _ble.engineState;
    final String mod = _ble.mode;
    final bool mainsOk = _ble.mainsPresent;

    if (!_hasPrevTelemetry) {
      _hasPrevTelemetry = true;
      _prevFaultCode = fc;
      _prevEngineState = eng;
      _prevMode = mod;
      _prevMainsPresent = mainsOk;
      if (fc != 0) _handleHardwareFaultCode(fc);
      if (!mainsOk) {
        final mf = faultTypeByName('MAINS FAIL');
        if (mf != null) reportFault(_id, mf);
      }
      return;
    }

    // 1. Hardware fault code transitions
    if (fc != _prevFaultCode) {
      if (fc != 0) {
        _handleHardwareFaultCode(fc);
      } else {
        clearActiveFault(_id, 'CRANK FAIL');
        clearActiveFault(_id, 'DG TRIP');
        clearActiveFault(_id, 'MAINS SENSOR OPEN');
        clearActiveFault(_id, 'DG SENSOR OPEN');
      }
      _prevFaultCode = fc;
    }

    // 2. Engine state transitions
    if (eng != _prevEngineState) {
      final wasRunning = _prevEngineState == 'RUN' ||
          _prevEngineState == 'CONFIRM' ||
          _prevEngineState == 'COOL';
      final isNowRunning = eng == 'RUN' || eng == 'CONFIRM';

      if (!wasRunning && isNowRunning) {
        DgHistoryStore.addEvent(
          _id,
          category: 'DG',
          title: 'DG Started',
          detail: 'Output ${_ble.dgVolt} V  •  Mode $mod',
        );
      } else if (_prevEngineState != 'COOL' && eng == 'COOL') {
        DgHistoryStore.addEvent(
          _id,
          category: 'DG',
          title: 'DG Cooldown Started',
          detail: 'Engine cooling before shutdown',
        );
      } else if (wasRunning && (eng == 'OFF' || eng == 'STOP' || eng == 'FAULT')) {
        DgHistoryStore.addEvent(
          _id,
          category: 'DG',
          title: eng == 'FAULT' ? 'DG Stopped (Fault)' : 'DG Stopped',
          detail: 'Load: ${_ble.loadSource}',
        );
      }

      if (eng == 'STOP_REST' || eng == 'STOP_FAIL') {
        final sf = faultTypeByName('DG STOP FAIL');
        if (sf != null) reportFault(_id, sf);
      }

      _prevEngineState = eng;
    }

    // 3. Mains supply transitions
    if (mainsOk != _prevMainsPresent) {
      if (!mainsOk) {
        final mf = faultTypeByName('MAINS FAIL');
        if (mf != null) reportFault(_id, mf);
        DgHistoryStore.addEvent(
          _id,
          category: 'MAINS',
          title: 'Mains Supply Failed',
          detail: 'Measured ${_ble.mainsVolt} V',
        );
      } else {
        clearActiveFault(_id, 'MAINS FAIL');
        DgHistoryStore.addEvent(
          _id,
          category: 'MAINS',
          title: 'Mains Supply Restored',
          detail: 'Measured ${_ble.mainsVolt} V',
        );
      }
      _prevMainsPresent = mainsOk;
    }

    // 4. Mode transitions
    if (mod.isNotEmpty && mod != _prevMode) {
      DgHistoryStore.addEvent(
        _id,
        category: 'MODE',
        title: 'Mode Changed to $mod',
      );
      _prevMode = mod;
    }
  }

  void _handleHardwareFaultCode(int code) {
    final String? faultName = switch (code) {
      1 => 'CRANK FAIL',
      2 => 'DG TRIP',
      3 => 'MAINS SENSOR OPEN',
      4 => 'DG SENSOR OPEN',
      _ => null,
    };
    if (faultName == null) return;
    final type = faultTypeByName(faultName);
    if (type != null) {
      reportFault(_id, type);
    }
    DgHistoryStore.addEvent(
      _id,
      category: 'FAULT',
      title: faultName,
      detail: type?.meaning ?? 'Controller fault code $code',
    );
  }

  @override
  void dispose() {
    _runHourTimer?.cancel();
    _ble.removeListener(_onTelemetryUpdate);
    _ble.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final faultNotifier = faultStoreFor(_id);

    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _ControlCockpit(
            controller: widget.controller,
            ble: _ble,
            onOpenFaults: () => setState(() => _tabIndex = 2),
          ),
          SettingsPage(
            controllerId: _id,
            controllerName: _name,
            isActive: _tabIndex == 1,
            ble: _ble,
          ),
          FaultsPage(
            controllerId: _id,
            controllerName: _name,
            ble: _ble,
          ),
          const AboutPage(showAppBar: false),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.border, width: 1)),
        ),
        child: ValueListenableBuilder<List<FaultEntry>>(
          valueListenable: faultNotifier,
          builder: (context, faults, _) {
            final alarmCount = faults.where((f) => !f.type.warning).length;
            final totalAlerts = faults.length;

            return NavigationBar(
              selectedIndex: _tabIndex.clamp(0, 3),
              onDestinationSelected: (i) => setState(() => _tabIndex = i),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard_rounded),
                  label: 'Control',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.tune_outlined),
                  selectedIcon: Icon(Icons.tune_rounded),
                  label: 'Settings',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: totalAlerts > 0,
                    backgroundColor: alarmCount > 0 ? p.danger : p.warning,
                    label: Text(
                      '$totalAlerts',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Icon(Icons.warning_amber_outlined),
                  ),
                  selectedIcon: Badge(
                    isLabelVisible: totalAlerts > 0,
                    backgroundColor: alarmCount > 0 ? p.danger : p.warning,
                    label: Text(
                      '$totalAlerts',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Icon(Icons.warning_amber_rounded),
                  ),
                  label: 'Faults',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.info_outline_rounded),
                  selectedIcon: Icon(Icons.info_rounded),
                  label: 'About',
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ControlCockpit extends StatelessWidget {
  final ControllerInfo controller;
  final BleLink ble;
  final VoidCallback onOpenFaults;

  const _ControlCockpit({
    required this.controller,
    required this.ble,
    required this.onOpenFaults,
  });

  Future<void> _sendMode(BuildContext context, String targetMode) async {
    if (!ble.isReadyForControl) {
      showAppSnack(context, 'Connect controller first', isError: true);
      return;
    }
    final cmd = targetMode == 'AUTO' ? 'MODE:AUTO' : 'MODE:MAN';
    final ok = await ble.sendCommand(cmd);
    if (!context.mounted) return;
    if (ok) {
      showAppSnack(context, 'Switched to $targetMode mode');
    } else {
      showAppSnack(context, 'Failed to change mode', isError: true);
    }
  }

  Future<void> _sendDgCommand(BuildContext context, bool start) async {
    if (!ble.isReadyForControl) {
      showAppSnack(context, 'Controller offline', isError: true);
      return;
    }
    if (!ble.isManualMode) {
      showAppSnack(
        context,
        'Switch to MANUAL mode first',
        isError: true,
      );
      return;
    }
    final ok = await ble.sendCommand(start ? 'DG:START' : 'DG:STOP');
    if (!context.mounted) return;
    if (ok) {
      showAppSnack(
        context,
        start ? 'Start command sent' : 'Stop command sent',
      );
    } else {
      showAppSnack(context, 'Command failed', isError: true);
    }
  }

  Future<void> _updatePasswordFlow(BuildContext context) async {
    final ctrl = TextEditingController();
    bool obscure = true;
    String? err;

    final nextPw = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final p = ctx.pal;
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            backgroundColor: p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: p.borderStrong),
            ),
            title: Text(
              'Update Controller Password',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enter the current pairing password for ${controller.name}.',
                  style: TextStyle(color: p.textMuted, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    errorText: err,
                    suffixIcon: IconButton(
                      onPressed: () => setLocal(() => obscure = !obscure),
                      icon: Icon(
                        obscure
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                  onChanged: (_) {
                    if (err != null) setLocal(() => err = null);
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text('Cancel', style: TextStyle(color: p.textMuted)),
              ),
              FilledButton(
                onPressed: () {
                  final v = ctrl.text.trim();
                  if (v.isEmpty) {
                    setLocal(() => err = 'Enter password');
                    return;
                  }
                  Navigator.of(ctx).pop(v);
                },
                child: const Text('Save & Connect'),
              ),
            ],
          ),
        );
      },
    );

    ctrl.dispose();
    if (nextPw == null || !context.mounted) return;
    await updateControllerCode(controller.id, nextPw);
    await ble.updatePairPasswordAndReconnect(nextPw);
  }

  Future<void> _editServiceInterval(
    BuildContext context,
    DgServiceStats stats,
  ) async {
    final ctrl = TextEditingController(text: '${stats.serviceIntervalHours}');
    String? err;

    final nextHours = await showDialog<int>(
      context: context,
      builder: (ctx) {
        final p = ctx.pal;
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            backgroundColor: p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: p.borderStrong),
            ),
            title: Text(
              'Service Interval',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Hours between services',
                hintText: '10 – 2000',
                suffixText: 'hrs',
                errorText: err,
              ),
              onChanged: (_) {
                if (err != null) setLocal(() => err = null);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text('Cancel', style: TextStyle(color: p.textMuted)),
              ),
              FilledButton(
                onPressed: () {
                  final v = int.tryParse(ctrl.text.trim());
                  if (v == null || v < 10 || v > 2000) {
                    setLocal(() => err = 'Enter 10 to 2000 hours');
                    return;
                  }
                  Navigator.of(ctx).pop(v);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    );

    ctrl.dispose();
    if (nextHours == null || !context.mounted) return;
    await DgHistoryStore.setServiceInterval(controller.id, nextHours);
    if (context.mounted) {
      showAppSnack(context, 'Service interval set to ${nextHours}h');
    }
  }

  Future<void> _confirmServiceDone(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = ctx.pal;
        return AlertDialog(
          backgroundColor: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: p.borderStrong),
          ),
          title: Text(
            'Mark Service Completed',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            'Reset the maintenance countdown timer to 0 hours from the current logged runtime?',
            style: TextStyle(color: p.textSecondary, fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancel', style: TextStyle(color: p.textMuted)),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );

    if (ok != true || !context.mounted) return;
    await DgHistoryStore.markServiceCompleted(controller.id);
    if (context.mounted) {
      showAppSnack(context, 'Service timer reset');
    }
  }

  ({String label, Color color, IconData icon}) _engineVisual(
    AppPalette p,
    bool online,
  ) {
    if (!online) {
      return (
        label: 'OFFLINE',
        color: p.textMuted,
        icon: Icons.bluetooth_disabled_rounded,
      );
    }
    if (ble.faultCode != 0 || ble.engineState == 'FAULT') {
      return (
        label: 'FAULT',
        color: p.danger,
        icon: Icons.warning_amber_rounded,
      );
    }
    switch (ble.engineState) {
      case 'RUN':
      case 'CONFIRM':
        return (
          label: 'RUNNING',
          color: p.ok,
          icon: Icons.power_settings_new_rounded,
        );
      case 'COOL':
        return (
          label: 'COOLDOWN',
          color: p.info,
          icon: Icons.ac_unit_rounded,
        );
      case 'CRANK':
      case 'START':
      case 'PREHEAT':
        return (
          label: 'CRANKING',
          color: p.warning,
          icon: Icons.bolt_rounded,
        );
      case 'STOP':
      case 'STOP_REST':
        return (
          label: 'STOPPING',
          color: p.warning,
          icon: Icons.stop_circle_outlined,
        );
      default:
        return (
          label: 'STANDBY',
          color: p.textSecondary,
          icon: Icons.pause_circle_outline_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final faultNotifier = faultStoreFor(controller.id);
    final statsNotifier = DgHistoryStore.statsNotifierFor(controller.id);

    return AnimatedBuilder(
      animation: Listenable.merge([ble, faultNotifier, statsNotifier]),
      builder: (context, _) {
        final bool ready = ble.isReadyForControl;
        final bool hasData = ble.connected && ble.hasTelemetry;
        final engine = _engineVisual(p, hasData);
        final activeAlarms =
            faultNotifier.value.where((f) => !f.type.warning).toList();
        final stats = statsNotifier.value;

        final bool canStart =
            ready && ble.isManualMode && !ble.isDgRunning && !ble.isCranking;
        final bool canStop = ready && ble.isManualMode;

        String controlHint;
        if (!ble.connected) {
          controlHint = 'Connect controller to enable DG commands';
        } else if (!ready) {
          controlHint = 'Waiting for controller password verification';
        } else if (ble.isOffMode) {
          controlHint = 'Controller selector is in OFF mode';
        } else if (!ble.isManualMode) {
          controlHint = 'Switch to MANUAL mode to start or stop generator';
        } else {
          controlHint = 'Manual control active — hold button 1 sec to execute';
        }

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 4,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  controller.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ready
                            ? p.ok
                            : (ble.busy ? p.warning : p.textMuted),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        ready
                            ? (ble.signalLabel.isNotEmpty
                                ? 'Connected • ${ble.signalLabel}'
                                : 'Connected')
                            : ble.status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ready ? p.ok : p.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (ready && ble.signalBars > 0) ...[
                      const SizedBox(width: 8),
                      SignalBars(
                        bars: ble.signalBars,
                        activeColor: p.ok,
                        inactiveColor: p.borderStrong,
                      ),
                    ],
                  ],
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: ble.connected ? 'Disconnect' : 'Reconnect',
                onPressed: ble.busy
                    ? null
                    : () {
                        if (ble.connected) {
                          ble.disconnect();
                        } else {
                          ble.connect();
                        }
                      },
                icon: ble.busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.accent,
                        ),
                      )
                    : Icon(
                        ble.connected
                            ? Icons.bluetooth_connected_rounded
                            : Icons.refresh_rounded,
                        size: 21,
                        color: ble.connected ? p.ok : p.textPrimary,
                      ),
              ),
              IconButton(
                tooltip: isDark ? 'Light Mode' : 'Dark Mode',
                onPressed: () =>
                    AppThemeController.instance.toggleBrightness(context),
                icon: Icon(
                  isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                  size: 20,
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                if (ble.bluetoothOff) ...[
                  _actionBanner(
                    p,
                    color: p.warning,
                    icon: Icons.bluetooth_disabled_rounded,
                    title: 'Bluetooth is turned off',
                    actionLabel: 'Enable',
                    onAction: () => ble.turnOnBluetooth(),
                  ),
                  const SizedBox(height: 12),
                ],
                if (ble.pairRejected) ...[
                  _actionBanner(
                    p,
                    color: p.danger,
                    icon: Icons.key_off_outlined,
                    title: ble.status,
                    actionLabel: 'Update Password',
                    onAction: () => _updatePasswordFlow(context),
                  ),
                  const SizedBox(height: 12),
                ],
                if (activeAlarms.isNotEmpty) ...[
                  _actionBanner(
                    p,
                    color: p.danger,
                    icon: Icons.warning_amber_rounded,
                    title: activeAlarms.length == 1
                        ? 'Active Alarm: ${activeAlarms.first.type.name}'
                        : '${activeAlarms.length} Active Alarms',
                    actionLabel: 'View',
                    onAction: onOpenFaults,
                  ),
                  const SizedBox(height: 12),
                ],

                // 1. Primary Engine & Transfer Status Strip
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: hasData
                          ? engine.color.withAlpha(110)
                          : p.border,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: engine.color.withAlpha(24),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: engine.color.withAlpha(110),
                              ),
                            ),
                            child: Icon(
                              engine.icon,
                              color: engine.color,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'GENERATOR STATE',
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  engine.label,
                                  style: TextStyle(
                                    color: engine.color,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _loadChip(p, hasData),
                        ],
                      ),
                      if (hasData &&
                          ble.systemText.trim().isNotEmpty &&
                          ble.systemText != 'OFFLINE') ...[
                        const SizedBox(height: 10),
                        const Divider(),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(Icons.terminal_rounded,
                                size: 14, color: p.textMuted),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                ble.systemText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 2. Dual Voltage Instrument Readout (Mains vs DG)
                Row(
                  children: [
                    Expanded(
                      child: _voltageMeterCard(
                        p,
                        title: 'MAINS',
                        volt: hasData ? ble.mainsVolt : null,
                        present: hasData && ble.mainsPresent,
                        onLoad: hasData && ble.loadSource == 'MAINS',
                        presentColor: p.info,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _voltageMeterCard(
                        p,
                        title: 'DG OUTPUT',
                        volt: hasData ? ble.dgVolt : null,
                        present: hasData && ble.dgPresent,
                        onLoad: hasData && ble.loadSource == 'DG',
                        presentColor: p.ok,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 3. Operator Control Deck (Visible immediately above the fold)
                Container(
                  padding: const EdgeInsets.all(14),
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
                          Text(
                            'OPERATING MODE',
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const Spacer(),
                          if (hasData && ble.isOffMode)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.danger.withAlpha(24),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: p.danger.withAlpha(120),
                                ),
                              ),
                              child: Text(
                                'SWITCH OFF',
                                style: TextStyle(
                                  color: p.danger,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<String>(
                          showSelectedIcon: false,
                          emptySelectionAllowed: true,
                          segments: const [
                            ButtonSegment(
                              value: 'AUTO',
                              label: Text('AUTO'),
                            ),
                            ButtonSegment(
                              value: 'MANUAL',
                              label: Text('MANUAL'),
                            ),
                          ],
                          selected: (!hasData || ble.isOffMode)
                              ? <String>{}
                              : {ble.isAutoMode ? 'AUTO' : 'MANUAL'},
                          onSelectionChanged: ready
                              ? (s) {
                                  if (s.isNotEmpty) {
                                    _sendMode(context, s.first);
                                  }
                                }
                              : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        controlHint,
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: HoldConfirmButton(
                              label: 'START DG',
                              subtitle: 'Hold 1 sec',
                              icon: Icons.play_arrow_rounded,
                              color: p.ok,
                              enabled: canStart,
                              onConfirmed: () => _sendDgCommand(context, true),
                              onShortPress: () =>
                                  showAppSnack(context, 'Hold 1 sec to start'),
                              onDisabledTap: () => showAppSnack(
                                context,
                                !ready
                                    ? 'Connect controller first'
                                    : (!ble.isManualMode
                                        ? 'Switch to MANUAL mode first'
                                        : 'Generator is already running'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: HoldConfirmButton(
                              label: 'STOP DG',
                              subtitle: 'Hold 1 sec',
                              icon: Icons.stop_rounded,
                              color: p.danger,
                              enabled: canStop,
                              onConfirmed: () => _sendDgCommand(context, false),
                              onShortPress: () =>
                                  showAppSnack(context, 'Hold 1 sec to stop'),
                              onDisabledTap: () => showAppSnack(
                                context,
                                !ready
                                    ? 'Connect controller first'
                                    : 'Switch to MANUAL mode first',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 4. Service & App-Logged Runtime Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: stats.isServiceDue
                          ? p.warning.withAlpha(150)
                          : p.border,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'APP LOGGED RUNTIME',
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Tracked while connected via Bluetooth',
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            stats.totalFormatted,
                            style: kTabularStyle.copyWith(
                              color: p.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: stats.progress,
                          minHeight: 6,
                          backgroundColor: p.surfaceAlt,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            stats.isServiceDue ? p.danger : p.accent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            stats.isServiceDue
                                ? 'Service due now'
                                : '${stats.hoursRemaining.toStringAsFixed(1)}h remaining to service',
                            style: kTabularStyle.copyWith(
                              color:
                                  stats.isServiceDue ? p.danger : p.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Interval: ${stats.serviceIntervalHours}h',
                            style: kTabularStyle.copyWith(
                              color: p.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _editServiceInterval(context, stats),
                              child: const Text('Set Interval'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _confirmServiceDone(context),
                              child: const Text('Mark Serviced'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _actionBanner(
    AppPalette p, {
    required Color color,
    required IconData icon,
    required String title,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withAlpha(130)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: color,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onAction,
            child: Text(
              actionLabel,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _loadChip(AppPalette p, bool hasData) {
    final String label;
    final Color color;

    if (!hasData) {
      label = 'NO LINK';
      color = p.textMuted;
    } else if (ble.loadSource == 'MAINS') {
      label = 'ON MAINS';
      color = p.info;
    } else if (ble.loadSource == 'DG') {
      label = 'ON DG';
      color = p.ok;
    } else {
      label = 'NO LOAD';
      color = p.warning;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(125)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _voltageMeterCard(
    AppPalette p, {
    required String title,
    required int? volt,
    required bool present,
    required bool onLoad,
    required Color presentColor,
  }) {
    final Color barColor = onLoad
        ? presentColor
        : (present ? p.accent : p.borderStrong);

    final String statusText;
    if (volt == null) {
      statusText = 'Offline';
    } else if (onLoad) {
      statusText = 'Supplying load';
    } else if (present) {
      statusText = 'Available';
    } else {
      statusText = 'Not present';
    }

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: onLoad ? presentColor.withAlpha(140) : p.border,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(height: 3, color: barColor),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: volt == null
                              ? p.borderStrong
                              : (present ? presentColor : p.textMuted),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (volt == null)
                    Text(
                      '--- V',
                      style: kTabularStyle.copyWith(
                        color: p.textMuted,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    )
                  else
                    _SmoothVoltageText(
                      value: volt,
                      style: kTabularStyle.copyWith(
                        color: p.textPrimary,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    statusText,
                    style: TextStyle(
                      color: onLoad ? presentColor : p.textMuted,
                      fontSize: 11.5,
                      fontWeight: onLoad ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Properly interpolates from the previous voltage reading to the new reading.
class _SmoothVoltageText extends StatefulWidget {
  final int value;
  final TextStyle style;

  const _SmoothVoltageText({required this.value, required this.style});

  @override
  State<_SmoothVoltageText> createState() => _SmoothVoltageTextState();
}

class _SmoothVoltageTextState extends State<_SmoothVoltageText> {
  late int _from;

  @override
  void initState() {
    super.initState();
    _from = widget.value;
  }

  @override
  void didUpdateWidget(covariant _SmoothVoltageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _from = oldWidget.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: _from, end: widget.value),
      duration: const Duration(milliseconds: 240),
      builder: (_, v, __) => Text('$v V', style: widget.style),
    );
  }
}
