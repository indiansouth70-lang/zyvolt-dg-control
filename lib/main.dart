import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'about_page.dart';
import 'app_updater.dart';
import 'ble_link.dart';
import 'controller_list_page.dart';
import 'controllers.dart';
import 'dg_history.dart';
import 'faults_page.dart';
import 'settings_page.dart';
import 'splash_page.dart';

void main() => runApp(const ZyvoltApp());

const String kLogoPath = 'file_000000003ec48208af56d581a069948c.png';

void openControllerPage(BuildContext context, ControllerInfo controller) {
  Navigator.of(context).push(
    PageRouteBuilder(
      pageBuilder: (_, __, ___) => RootShell(controller: controller),
      transitionsBuilder: (_, anim, __, child) {
        final curved =
            CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class ZyvoltApp extends StatelessWidget {
  const ZyvoltApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ZYVOLT DG CONTROL',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F1B29),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFF9800),
          secondary: Color(0xFF10B8D0),
          surface: Color(0xFF1B2D42),
        ),
        useMaterial3: true,
      ),
      home: SplashPage(
        next: ControllerListPage(openController: openControllerPage),
      ),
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
  // Pages: 0 = HOME, 1 = SETTINGS, 2 = FAULTS
  int tabIndex = 0;
  bool showSettings = false;
  late final BleLink _ble;
  final ValueNotifier<DgServiceStats> _serviceStats = ValueNotifier(
    const DgServiceStats(totalRunSeconds: 0, lastServiceSeconds: 0),
  );
  Timer? _runHourTimer;

  int _lastFaultCode = 0;
  bool? _lastMainsPresent;
  String _lastEngineState = 'OFF';
  String? _lastMode;
  bool _wasDgRunning = false;
  bool _hasBaseline = false;

  @override
  void initState() {
    super.initState();
    _ble = BleLink(
      widget.controller.name,
      pairPassword: widget.controller.code,
    );
    _ble.addListener(_syncUnoFaults);
    _loadServiceStats();
    _runHourTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (_ble.connected && _ble.hasTelemetry && _ble.isDgRunning) {
        final updated =
            await DgHistoryStore.addRunSeconds(widget.controller.id, 15);
        if (mounted) _serviceStats.value = updated;
      }
    });
  }

  Future<void> _loadServiceStats() async {
    final stats = await DgHistoryStore.loadServiceStats(widget.controller.id);
    if (mounted) _serviceStats.value = stats;
  }

  void _syncUnoFaults() {
    if (!_ble.connected || !_ble.hasTelemetry) {
      _hasBaseline = false;
      return;
    }

    final id = widget.controller.id;

    // First packet after (re)connect is a snapshot, not a transition: record
    // it as the baseline so a weak link doesn't re-log the same fault or
    // "DG Started" on every reconnect.
    if (!_hasBaseline) {
      _hasBaseline = true;
      _lastFaultCode = _ble.faultCode;
      _lastEngineState = _ble.engineState;
      _wasDgRunning = _ble.isDgRunning;
      _lastMode = _ble.mode;
      _lastMainsPresent = _ble.mainsPresent;
      final active = faultStoreFor(id).value;
      if (!_ble.mainsPresent &&
          !active.any((f) => f.type.name == kFaultTypes[6].name)) {
        reportFault(id, kFaultTypes[6]); // MAINS FAIL warning
      }
      if (_ble.faultCode == 1 &&
          !active.any((f) => f.type.name == kFaultTypes[0].name)) {
        reportFault(id, kFaultTypes[0]);
      } else if (_ble.faultCode == 2 &&
          !active.any((f) => f.type.name == kFaultTypes[3].name)) {
        reportFault(id, kFaultTypes[3]);
      }
      return;
    }

    // 1. Fault transitions
    if (_ble.faultCode != _lastFaultCode) {
      if (_ble.faultCode == 1) {
        reportFault(id, kFaultTypes[0]); // CRANK FAIL
        DgHistoryStore.addEvent(
          id,
          category: 'FAULT',
          title: 'CRANK FAIL',
          detail: 'All crank attempts failed',
        );
      } else if (_ble.faultCode == 2) {
        reportFault(id, kFaultTypes[3]); // DG TRIP
        DgHistoryStore.addEvent(
          id,
          category: 'FAULT',
          title: 'DG TRIP',
          detail: 'Generator stopped unexpectedly',
        );
      } else if (_ble.faultCode == 0 && _lastFaultCode != 0) {
        acknowledgeAlarms(id);
      }
      _lastFaultCode = _ble.faultCode;
    }

    if (_ble.engineState == 'STOP_REST' && _lastEngineState != 'STOP_REST') {
      reportFault(id, kFaultTypes[1]); // DG STOP FAIL
      DgHistoryStore.addEvent(
        id,
        category: 'FAULT',
        title: 'DG STOP FAIL',
        detail: 'Engine still running after stop command',
      );
    }

    // 2. DG Run / Stop activity events
    final bool runningNow = _ble.isDgRunning;
    if (runningNow && !_wasDgRunning) {
      DgHistoryStore.addEvent(
        id,
        category: 'DG',
        title: 'DG Started',
        detail: 'Mode: ${_ble.mode}  •  DG: ${_ble.dgVolt} V',
      );
    } else if (!runningNow && _wasDgRunning && _ble.engineState == 'OFF') {
      DgHistoryStore.addEvent(
        id,
        category: 'DG',
        title: 'DG Stopped',
        detail: 'Mode: ${_ble.mode}',
      );
    }
    _wasDgRunning = runningNow;
    _lastEngineState = _ble.engineState;

    // 3. Mains Fail / Restore events
    if (_lastMainsPresent == true && !_ble.mainsPresent) {
      reportFault(id, kFaultTypes[6]); // MAINS FAIL warning
      DgHistoryStore.addEvent(
        id,
        category: 'MAINS',
        title: 'Mains Failed',
        detail: 'Voltage dropped to ${_ble.mainsVolt} V',
      );
    } else if (_lastMainsPresent == false && _ble.mainsPresent) {
      DgHistoryStore.addEvent(
        id,
        category: 'MAINS',
        title: 'Mains Restored',
        detail: 'Mains at ${_ble.mainsVolt} V',
      );
    }

    if (_ble.mainsPresent) {
      final store = faultStoreFor(id);
      if (store.value.any((f) => f.type.name == 'MAINS FAIL')) {
        store.value =
            store.value.where((f) => f.type.name != 'MAINS FAIL').toList();
      }
    }
    _lastMainsPresent = _ble.mainsPresent;

    // 4. Mode changes
    if (_lastMode != null && _lastMode != _ble.mode) {
      DgHistoryStore.addEvent(
        id,
        category: 'MODE',
        title: 'Switched to ${_ble.mode} Mode',
      );
    }
    _lastMode = _ble.mode;
  }

  @override
  void dispose() {
    _runHourTimer?.cancel();
    _ble.removeListener(_syncUnoFaults);
    _ble.dispose();
    _serviceStats.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    setState(() {
      tabIndex = page;
      if (page != 1) showSettings = false;
    });
  }

  void _openSettings() {
    setState(() {
      showSettings = true;
      tabIndex = 1;
    });
  }

  NavigationDestination _destination(int page) {
    const orange = Color(0xFFFF9800);
    switch (page) {
      case 0:
        return const NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard, color: orange),
          label: 'HOME',
        );
      case 1:
        return const NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings, color: orange),
          label: 'SETTINGS',
        );
      default:
        return const NavigationDestination(
          icon: Icon(Icons.warning_amber_outlined),
          selectedIcon: Icon(Icons.warning_amber_rounded, color: orange),
          label: 'FAULTS',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final List<int> visible = showSettings ? [0, 1, 2] : [0, 2];
    return Scaffold(
      body: IndexedStack(
        index: tabIndex,
        children: [
          DashboardScreen(
            controller: c,
            ble: _ble,
            serviceStats: _serviceStats,
            onSecretUnlock: _openSettings,
            onOpenFaults: () => _goTo(2),
          ),
          SettingsPage(
            controllerId: c.id,
            controllerName: c.name,
            isActive: tabIndex == 1,
            ble: _ble,
          ),
          FaultsPage(
            controllerId: c.id,
            controllerName: c.name,
            ble: _ble,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: visible.indexOf(tabIndex),
        backgroundColor: const Color(0xFF1B2D42),
        indicatorColor: const Color(0xFFFF9800).withOpacity(.25),
        onDestinationSelected: (i) => _goTo(visible[i]),
        destinations: [for (final p in visible) _destination(p)],
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  final ControllerInfo controller;
  final BleLink ble;
  final ValueNotifier<DgServiceStats> serviceStats;
  final VoidCallback onSecretUnlock;
  final VoidCallback onOpenFaults;

  const DashboardScreen({
    super.key,
    required this.controller,
    required this.ble,
    required this.serviceStats,
    required this.onSecretUnlock,
    required this.onOpenFaults,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _logoTaps = 0;
  DateTime? _lastLogoTap;

  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const green = Color(0xFF22C55E);
  static const panel = Color(0xFF1B2D42);
  static const muted = Color(0xFF9FB0C2);
  static const red = Color(0xFFFF5964);
  static const amber = Color(0xFFFFC857);

  BleLink get _ble => widget.ble;

  void _showSnack(String text) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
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

  void _onLogoTap() {
    final now = DateTime.now();
    if (_lastLogoTap == null ||
        now.difference(_lastLogoTap!) > const Duration(seconds: 2)) {
      _logoTaps = 0;
    }
    _lastLogoTap = now;
    _logoTaps++;
    if (_logoTaps >= 5) {
      _logoTaps = 0;
      widget.onSecretUnlock();
    }
  }

  Future<void> _sendControlCommand(String cmd, String label) async {
    if (!_ble.connected) {
      _showSnack('Connect controller first');
      return;
    }
    final ok = await _ble.sendCommand(cmd);
    if (!mounted) return;
    _showSnack(ok ? '$label command sent' : 'Failed to send $label');
  }

  Future<void> _confirmManualAction({
    required bool isStart,
    required bool hasData,
  }) async {
    if (!_ble.connected) {
      _showSnack('Connect controller first');
      return;
    }
    if (_ble.needsPassword) {
      _showSnack('Controller password error. Edit controller to fix it.');
      return;
    }
    if (!hasData) {
      _showSnack('Waiting for controller data...');
      return;
    }
    if (_ble.isAutoMode) {
      _showSnack(
        isStart
            ? 'Switch to MANUAL mode to START manually'
            : 'Switch to MANUAL mode to STOP manually',
      );
      return;
    }

    HapticFeedback.mediumImpact();
    final actionColor = isStart ? orange : red;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: actionColor.withOpacity(.5)),
        ),
        title: Row(
          children: [
            Icon(
              isStart ? Icons.play_circle_outline : Icons.stop_circle_outlined,
              color: actionColor,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isStart ? 'CONFIRM START DG?' : 'CONFIRM STOP DG?',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          isStart
              ? 'Send START command to ${widget.controller.name} now?'
              : 'Send STOP command to shut down ${widget.controller.name} now?',
          style: const TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL', style: TextStyle(color: muted)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: actionColor,
              foregroundColor: Colors.black,
            ),
            child: Text(
              isStart ? 'START NOW' : 'STOP NOW',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
      await _sendControlCommand(
        isStart ? 'DG:START' : 'DG:STOP',
        isStart ? 'START' : 'STOP',
      );
    }
  }

  Future<void> _confirmModeChange(bool newAuto) async {
    if (!_ble.connected) {
      _showSnack('Connect controller first');
      return;
    }
    if (_ble.needsPassword) {
      _showSnack('Controller password error. Edit controller to fix it.');
      return;
    }
    if (!_ble.hasTelemetry) {
      _showSnack('Waiting for controller data...');
      return;
    }
    if (newAuto == _ble.isAutoMode) return;

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Change mode? (${widget.controller.name})'),
        content: Text(
          'Switch controller to ${newAuto ? 'AUTO' : 'MANUAL'} mode?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: orange,
              foregroundColor: Colors.black,
            ),
            child: const Text('CONFIRM'),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
      await _sendControlCommand(
        newAuto ? 'MODE:AUTO' : 'MODE:MANUAL',
        newAuto ? 'AUTO mode' : 'MANUAL mode',
      );
    }
  }

  Future<void> _openServiceReminderDialog(DgServiceStats current) async {
    final result = await showDialog<_ServiceDialogResult>(
      context: context,
      builder: (_) => _ServiceAdjustDialog(stats: current),
    );
    if (result == null || !mounted) return;

    if (result.markDone) {
      final updated =
          await DgHistoryStore.markServiceCompleted(widget.controller.id);
      if (mounted) {
        widget.serviceStats.value = updated;
        _showSnack('Service marked done! Countdown reset.');
      }
    } else if (result.newIntervalHours != null) {
      final updated = await DgHistoryStore.setServiceInterval(
        widget.controller.id,
        result.newIntervalHours!,
      );
      if (mounted) {
        widget.serviceStats.value = updated;
        _showSnack(
          'Service reminder set to every ${updated.serviceIntervalHours} hours',
        );
      }
    }
  }

  String _engineLabel(BleLink ble) {
    if (!ble.connected) return 'OFFLINE';
    if (ble.needsPassword) return 'PASSWORD ERROR';
    if (!ble.hasTelemetry) return 'SYNCING...';
    switch (ble.engineState) {
      case 'RUN':
        return 'RUNNING';
      case 'CRANK':
        return 'CRANKING';
      case 'REST':
        return 'CRANK REST';
      case 'CONFIRM':
        return 'DG CHECK';
      case 'STOP':
        return 'STOPPING';
      case 'STOP_REST':
        return 'STOP FAIL';
      default:
        return 'STOPPED';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_ble, widget.serviceStats]),
      builder: (context, _) {
        final stats = widget.serviceStats.value;
        return ValueListenableBuilder<List<FaultEntry>>(
          valueListenable: faultStoreFor(widget.controller.id),
          builder: (context, faults, _) {
            final alarmList = faults.where((f) => !f.type.warning).toList();
            final warningList = faults.where((f) => f.type.warning).toList();
            final FaultType? top = alarmList.isNotEmpty
                ? alarmList.first.type
                : (warningList.isNotEmpty ? warningList.first.type : null);

            final bool isLive = _ble.connected;
            final bool authError = _ble.needsPassword;
            final Color linkColor =
                authError ? red : (isLive ? green : muted);
            final bool hasData = isLive && _ble.hasTelemetry;
            final bool isRunning = hasData && _ble.isDgRunning;
            final bool isCranking = hasData && _ble.engineState == 'CRANK';
            final bool hasFault = hasData && _ble.faultCode != 0;
            final int totalFaults = alarmList.length;

            final Color stateColor = !isLive
                ? muted
                : hasFault
                    ? red
                    : isCranking
                        ? amber
                        : isRunning
                            ? green
                            : orange;

            return SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back, color: muted),
                        tooltip: 'Back',
                        visualDensity: VisualDensity.compact,
                      ),
                      GestureDetector(
                        onTap: _onLogoTap,
                        child: ClipOval(
                          child: Image.asset(
                            kLogoPath,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            cacheWidth: 160,
                            errorBuilder: (context, error, stack) => Container(
                              width: 48,
                              height: 48,
                              color: panel,
                              child: const Icon(
                                Icons.bolt,
                                color: orange,
                                size: 26,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ZYVOLT',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2,
                              ),
                            ),
                            Text(
                              'DG CONTROL SYSTEM',
                              style: TextStyle(
                                fontSize: 10,
                                color: muted,
                                letterSpacing: 1.7,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const AboutPage()),
                        ),
                        icon: const Icon(Icons.info_outline, color: muted),
                        tooltip: 'About',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.controller.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: orange,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      if (isLive && _ble.signalBars > 0) ...[
                        _SignalBadge(
                          bars: _ble.signalBars,
                          label: _ble.signalLabel,
                        ),
                        const SizedBox(width: 6),
                      ],
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: linkColor.withOpacity(.14),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: linkColor.withOpacity(.55),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _PulseDot(
                              color: linkColor,
                              pulse: isLive && !authError,
                              size: 7,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              authError
                                  ? 'PASSWORD ERROR'
                                  : (isLive ? 'ONLINE' : 'OFFLINE'),
                              style: TextStyle(
                                color: linkColor,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_ble.bluetoothOff && !isLive) ...[
                    _bluetoothOffBanner(),
                    const SizedBox(height: 10),
                  ],
                  AnimatedSize(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    child: top != null
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _faultBanner(top, faults.length),
                          )
                        : const SizedBox.shrink(),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOut,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1B2D42), Color(0xFF111E2D)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: stateColor.withOpacity(
                          isRunning || hasFault || isCranking ? .65 : .30,
                        ),
                      ),
                      boxShadow: isRunning || hasFault
                          ? [
                              BoxShadow(
                                color: stateColor.withOpacity(.14),
                                blurRadius: 18,
                                spreadRadius: 1,
                              ),
                            ]
                          : const [],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'GENERATOR STATUS',
                          style: TextStyle(
                            color: muted,
                            fontSize: 11,
                            letterSpacing: 1.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            _PulseDot(
                              color: stateColor,
                              pulse: isRunning || isCranking || hasFault,
                              size: 13,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 250),
                                child: Align(
                                  key: ValueKey(_engineLabel(_ble)),
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    _engineLabel(_ble),
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            _SpinningGeneratorIcon(
                              spinning: isRunning || isCranking,
                              color: stateColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          hasData
                              ? 'System: ${_ble.systemText}  •  Mode: ${_ble.mode}'
                              : _ble.status,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _PowerFlowStrip(
                    hasData: hasData,
                    mainsOn: hasData && _ble.mainsPresent,
                    dgOn: hasData && _ble.dgPresent,
                    loadSource: hasData ? _ble.loadSource : 'NONE',
                  ),
                  const SizedBox(height: 14),
                  _lcdCard(hasData),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _animatedVoltCard(
                          'MAINS',
                          hasData ? _ble.mainsVolt : null,
                          hasData
                              ? (_ble.mainsPresent ? 'OK' : 'FAIL')
                              : 'OFFLINE',
                          Icons.power,
                          hasData && _ble.mainsPresent ? green : orange,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _animatedVoltCard(
                          'DG VOLTAGE',
                          hasData ? _ble.dgVolt : null,
                          hasData
                              ? (_ble.dgPresent ? 'ON' : 'OFF')
                              : 'OFFLINE',
                          Icons.speed,
                          cyan,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _metricCard(
                          'RUNNING HOURS',
                          stats.totalFormatted,
                          Icons.timer_outlined,
                          cyan,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: widget.onOpenFaults,
                          child: _metricCard(
                            'FAULT COUNT',
                            '$totalFaults',
                            Icons.warning_amber_rounded,
                            red,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _serviceReminderCard(stats),
                  const SizedBox(height: 18),
                  const Text(
                    'CONTROL PANEL',
                    style: TextStyle(
                      color: muted,
                      fontSize: 11,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: HoldActionButton(
                          label: 'START',
                          icon: Icons.play_arrow_rounded,
                          color: orange,
                          onConfirmed: () => _confirmManualAction(
                            isStart: true,
                            hasData: hasData,
                          ),
                          onShortPress: () =>
                              _showSnack('Hold the button for 1 second'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: HoldActionButton(
                          label: 'STOP',
                          icon: Icons.stop_rounded,
                          color: red,
                          onConfirmed: () => _confirmManualAction(
                            isStart: false,
                            hasData: hasData,
                          ),
                          onShortPress: () =>
                              _showSnack('Hold the button for 1 second'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withOpacity(.06)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.tune, color: cyan, size: 25),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CONTROL MODE',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: muted,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'AUTO / MANUAL',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: true, label: Text('AUTO')),
                            ButtonSegment(value: false, label: Text('MANUAL')),
                          ],
                          selected: {hasData ? _ble.isAutoMode : true},
                          showSelectedIcon: false,
                          style: ButtonStyle(
                            textStyle: WidgetStateProperty.all(
                              const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          onSelectionChanged: (selection) =>
                              _confirmModeChange(selection.first),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _connectionCard(),
                  const SizedBox(height: 18),
                  const Center(
                    child: Text(
                      'ZYVOLT ELECTRICAL  •  VERSION ${AppUpdater.currentVersion}',
                      style: TextStyle(
                        color: Color(0xFF6F8296),
                        fontSize: 9,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _bluetoothOffBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: amber.withOpacity(.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: amber.withOpacity(.55)),
      ),
      child: Row(
        children: [
          const Icon(Icons.bluetooth_disabled, color: amber, size: 22),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BLUETOOTH IS OFF',
                  style: TextStyle(
                    color: amber,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Turn on Bluetooth to connect to your DG controller.',
                  style: TextStyle(color: Colors.white, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: amber,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _ble.turnOnBluetooth,
            child: const Text(
              'TURN ON',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _serviceReminderCard(DgServiceStats stats) {
    final bool due = stats.isServiceDue;
    final double ratio = stats.serviceIntervalHours > 0
        ? (stats.hoursSinceService / stats.serviceIntervalHours)
            .clamp(0.0, 1.0)
        : 0.0;
    final Color barColor = due ? red : (ratio >= 0.85 ? amber : cyan);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: due ? red.withOpacity(.6) : Colors.white.withOpacity(.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                due ? Icons.build_circle : Icons.build_outlined,
                color: barColor,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  due
                      ? 'SERVICE DUE NOW!'
                      : 'NEXT SERVICE (${stats.serviceIntervalHours}h INTERVAL)',
                  style: TextStyle(
                    color: due ? red : muted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: orange,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _openServiceReminderDialog(stats),
                icon: const Icon(Icons.edit_outlined, size: 14),
                label: const Text(
                  'ADJUST',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: Colors.white.withOpacity(.08),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 7),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Used: ${stats.hoursSinceService.toStringAsFixed(1)} h',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              Text(
                due
                    ? 'Oil / Filter Service Overdue'
                    : '${stats.hoursRemaining.toStringAsFixed(1)} h remaining',
                style: TextStyle(
                  color: due ? red : Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _connectionCard() {
    final bool on = _ble.connected;
    final bool scanning = _ble.busy;
    final String cleanStatus = on
        ? 'Connected to ${widget.controller.name}'
        : _ble.status;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (on ? cyan : Colors.white).withOpacity(on ? .35 : .06),
        ),
      ),
      child: Row(
        children: [
          _RadarIcon(
            scanning: scanning,
            connected: on,
            color: on ? cyan : (scanning ? orange : muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CONTROLLER LINK',
                  style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: .8),
                ),
                const SizedBox(height: 4),
                Text(
                  cleanStatus,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: scanning ? null : (on ? _ble.disconnect : _ble.connect),
            style: OutlinedButton.styleFrom(
              foregroundColor: cyan,
              side: const BorderSide(color: cyan),
            ),
            child: Text(scanning ? 'WAIT...' : (on ? 'DISCONNECT' : 'CONNECT')),
          ),
        ],
      ),
    );
  }

  Widget _faultBanner(FaultType t, int total) {
    final Color color = t.warning ? amber : red;
    final IconData icon =
        t.warning ? Icons.info_outline : Icons.warning_amber_rounded;
    final String extra = total > 1 ? '  (+${total - 1})' : '';
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: widget.onOpenFaults,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withOpacity(.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(.55)),
        ),
        child: Row(
          children: [
            _PulseDot(color: color, pulse: !t.warning, size: 10),
            const SizedBox(width: 10),
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${t.name}$extra',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    t.meaning,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: color),
          ],
        ),
      ),
    );
  }

  Widget _lcdCard(bool hasData) {
    final bool hasFault = hasData && _ble.faultCode != 0;
    final Color systemColor = !hasData ? muted : (hasFault ? red : cyan);
    return Container(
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
              Icon(Icons.developer_board, color: cyan, size: 20),
              SizedBox(width: 9),
              Text(
                'CONTROLLER DISPLAY',
                style: TextStyle(
                  color: muted,
                  fontSize: 11,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _lcdRow('MODE', hasData ? _ble.mode : '--', Colors.white),
          _lcdRow('LOAD', hasData ? _ble.loadSource : '--', Colors.white),
          _lcdRow(
            'VOLTAGE',
            hasData ? '${_ble.activeVolt} V' : '-- V',
            Colors.white,
          ),
          _lcdRow(
            'SYSTEM',
            hasData ? _ble.systemText : 'OFFLINE',
            systemColor,
          ),
        ],
      ),
    );
  }

  Widget _lcdRow(String label, String value, Color valueColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: const TextStyle(
                color: muted,
                fontSize: 11,
                letterSpacing: 1.2,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Align(
                key: ValueKey('$label:$value'),
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    color: valueColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _animatedVoltCard(
    String title,
    int? volt,
    String badge,
    IconData icon,
    Color accent,
  ) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: accent, size: 23),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withOpacity(.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    color: accent,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              color: muted,
              fontSize: 10,
              letterSpacing: 1.1,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          volt == null
              ? const Text(
                  '-- V',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                )
              : TweenAnimationBuilder<int>(
                  tween: IntTween(begin: volt, end: volt),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOut,
                  builder: (_, val, __) => Text(
                    '$val V',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
        ],
      ),
    );
  }

  Widget _metricCard(
    String title,
    String value,
    IconData icon,
    Color accent,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(.06)),
      ),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 9,
                    letterSpacing: .7,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SignalBadge extends StatelessWidget {
  final int bars; // 1..4
  final String label;

  const _SignalBadge({required this.bars, required this.label});

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF22C55E);
    const amber = Color(0xFFFFC857);
    const red = Color(0xFFFF5964);
    final Color c = bars >= 3 ? green : (bars == 2 ? amber : red);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: c.withOpacity(.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.withOpacity(.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (int i = 1; i <= 4; i++)
            Container(
              width: 3,
              height: 4.0 + (i * 2.5),
              margin: const EdgeInsets.only(right: 2),
              decoration: BoxDecoration(
                color: i <= bars ? c : Colors.white.withOpacity(.18),
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              color: c,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceDialogResult {
  final int? newIntervalHours;
  final bool markDone;

  const _ServiceDialogResult({
    this.newIntervalHours,
    this.markDone = false,
  });
}

class _ServiceAdjustDialog extends StatefulWidget {
  final DgServiceStats stats;

  const _ServiceAdjustDialog({required this.stats});

  @override
  State<_ServiceAdjustDialog> createState() => _ServiceAdjustDialogState();
}

class _ServiceAdjustDialogState extends State<_ServiceAdjustDialog> {
  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const panel = Color(0xFF1B2D42);
  static const muted = Color(0xFF9FB0C2);

  late final TextEditingController _ctrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: widget.stats.serviceIntervalHours.toString(),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final v = int.tryParse(_ctrl.text.trim());
    if (v == null || v < 10 || v > 2000) {
      setState(() => _error = 'Enter hours between 10 and 2000');
      return;
    }
    Navigator.of(context).pop(_ServiceDialogResult(newIntervalHours: v));
  }

  @override
  Widget build(BuildContext context) {
    const presets = [50, 100, 200, 250, 500];
    return AlertDialog(
      backgroundColor: panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: orange.withOpacity(.4)),
      ),
      title: const Text(
        'ADJUST SERVICE REMINDER',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Set oil / filter service interval (hours):',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final h in presets)
                ChoiceChip(
                  label: Text('${h}h'),
                  selected: _ctrl.text.trim() == '$h',
                  selectedColor: orange,
                  labelStyle: TextStyle(
                    color: _ctrl.text.trim() == '$h'
                        ? Colors.black
                        : Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                  onSelected: (_) => setState(() {
                    _ctrl.text = '$h';
                    _error = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Custom Hours (10 - 2000)',
              suffixText: 'hrs',
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: cyan,
                side: BorderSide(color: cyan.withOpacity(.6)),
              ),
              onPressed: () => Navigator.of(context).pop(
                const _ServiceDialogResult(markDone: true),
              ),
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text(
                'MARK SERVICE DONE (RESET)',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('CANCEL', style: TextStyle(color: muted)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: orange,
            foregroundColor: Colors.black,
          ),
          onPressed: _save,
          child: const Text(
            'SAVE',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
      ],
    );
  }
}

class _PulseDot extends StatefulWidget {
  final Color color;
  final bool pulse;
  final double size;

  const _PulseDot({required this.color, required this.pulse, this.size = 10});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (widget.pulse) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _PulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulse != oldWidget.pulse) {
      if (widget.pulse) {
        _ctrl.repeat(reverse: true);
      } else {
        _ctrl.stop();
        _ctrl.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final double glow = widget.pulse ? (4 + 8 * _ctrl.value) : 0;
        final double scale = widget.pulse ? (0.9 + 0.2 * _ctrl.value) : 1.0;
        return Transform.scale(
          scale: scale,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              boxShadow: widget.pulse
                  ? [
                      BoxShadow(
                        color: widget.color.withOpacity(.6),
                        blurRadius: glow,
                        spreadRadius: 1,
                      ),
                    ]
                  : const [],
            ),
          ),
        );
      },
    );
  }
}

class _SpinningGeneratorIcon extends StatefulWidget {
  final bool spinning;
  final Color color;

  const _SpinningGeneratorIcon({required this.spinning, required this.color});

  @override
  State<_SpinningGeneratorIcon> createState() => _SpinningGeneratorIconState();
}

class _SpinningGeneratorIconState extends State<_SpinningGeneratorIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (widget.spinning) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _SpinningGeneratorIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spinning != oldWidget.spinning) {
      if (widget.spinning) {
        _ctrl.repeat();
      } else {
        _ctrl.stop();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _ctrl,
      child: Icon(
        widget.spinning ? Icons.toys_rounded : Icons.electric_bolt,
        color: widget.color,
        size: 28,
      ),
    );
  }
}

class _RadarIcon extends StatefulWidget {
  final bool scanning;
  final bool connected;
  final Color color;

  const _RadarIcon({
    required this.scanning,
    required this.connected,
    required this.color,
  });

  @override
  State<_RadarIcon> createState() => _RadarIconState();
}

class _RadarIconState extends State<_RadarIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
    if (widget.scanning) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _RadarIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scanning != oldWidget.scanning) {
      if (widget.scanning) {
        _ctrl.repeat();
      } else {
        _ctrl.stop();
        _ctrl.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 38,
      height: 38,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (widget.scanning)
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) => Container(
                width: 24 + 14 * _ctrl.value,
                height: 24 + 14 * _ctrl.value,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.color
                        .withOpacity((1 - _ctrl.value).clamp(0.0, 1.0)),
                    width: 2,
                  ),
                ),
              ),
            ),
          Icon(
            widget.connected
                ? Icons.bluetooth_connected
                : (widget.scanning
                    ? Icons.bluetooth_searching
                    : Icons.bluetooth_disabled),
            color: widget.color,
            size: 26,
          ),
        ],
      ),
    );
  }
}

class _PowerFlowStrip extends StatefulWidget {
  final bool hasData;
  final bool mainsOn;
  final bool dgOn;
  final String loadSource;

  const _PowerFlowStrip({
    required this.hasData,
    required this.mainsOn,
    required this.dgOn,
    required this.loadSource,
  });

  @override
  State<_PowerFlowStrip> createState() => _PowerFlowStripState();
}

class _PowerFlowStripState extends State<_PowerFlowStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  bool get _flowing =>
      widget.hasData &&
      (widget.loadSource == 'MAINS' || widget.loadSource == 'DG');

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (_flowing) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _PowerFlowStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool shouldFlow = _flowing;
    if (shouldFlow && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!shouldFlow && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF22C55E);
    const cyan = Color(0xFF10B8D0);
    const orange = Color(0xFFFF9800);
    const muted = Color(0xFF9FB0C2);
    const panel = Color(0xFF1B2D42);

    final bool onMains = widget.hasData && widget.loadSource == 'MAINS';
    final bool onDg = widget.hasData && widget.loadSource == 'DG';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(.06)),
      ),
      child: Row(
        children: [
          _node('MAINS', Icons.power, widget.mainsOn ? green : muted, onMains),
          Expanded(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) => CustomPaint(
                size: const Size(double.infinity, 20),
                painter: _FlowTrackPainter(
                  active: onMains,
                  reverse: false,
                  progress: _ctrl.value,
                  color: green,
                ),
              ),
            ),
          ),
          _node(
            'LOAD',
            Icons.home_work_outlined,
            onMains ? green : (onDg ? cyan : orange),
            onMains || onDg,
          ),
          Expanded(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) => CustomPaint(
                size: const Size(double.infinity, 20),
                painter: _FlowTrackPainter(
                  active: onDg,
                  reverse: true,
                  progress: _ctrl.value,
                  color: cyan,
                ),
              ),
            ),
          ),
          _node('DG', Icons.electric_bolt, widget.dgOn ? cyan : muted, onDg),
        ],
      ),
    );
  }

  Widget _node(String label, IconData icon, Color color, bool highlight) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(highlight ? .18 : .08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(highlight ? .8 : .25)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: FontWeight.w900,
              letterSpacing: .8,
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowTrackPainter extends CustomPainter {
  final bool active;
  final bool reverse;
  final double progress;
  final Color color;

  _FlowTrackPainter({
    required this.active,
    required this.reverse,
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    final Paint linePaint = Paint()
      ..color = active ? color.withOpacity(.35) : Colors.white.withOpacity(.12)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(4, y), Offset(size.width - 4, y), linePaint);

    if (!active) return;

    final Paint dotPaint = Paint()..color = color;
    for (int i = 0; i < 3; i++) {
      final double t = (progress + i / 3.0) % 1.0;
      final double norm = reverse ? (1.0 - t) : t;
      final double x = 4 + (size.width - 8) * norm;
      canvas.drawCircle(Offset(x, y), 3.3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _FlowTrackPainter old) {
    return old.active != active ||
        old.progress != progress ||
        old.color != color;
  }
}

class HoldActionButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onConfirmed;
  final VoidCallback onShortPress;

  const HoldActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onConfirmed,
    required this.onShortPress,
  });

  @override
  State<HoldActionButton> createState() => _HoldActionButtonState();
}

class _HoldActionButtonState extends State<HoldActionButton>
    with SingleTickerProviderStateMixin {
  static const muted = Color(0xFF9FB0C2);

  late final AnimationController _controller;
  bool _completed = false;
  bool _pressing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _completed = true;
          if (mounted) setState(() => _pressing = false);
          widget.onConfirmed();
          _controller.reset();
        }
      });
  }

  void _onDown() {
    _completed = false;
    setState(() => _pressing = true);
    _controller.forward(from: 0);
  }

  void _onUp() {
    setState(() => _pressing = false);
    if (_completed) {
      _completed = false;
      return;
    }
    _controller.reverse();
    widget.onShortPress();
  }

  void _onCancel() {
    setState(() => _pressing = false);
    if (_completed) return;
    _controller.reverse();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    return GestureDetector(
      onTapDown: (_) => _onDown(),
      onTapUp: (_) => _onUp(),
      onTapCancel: _onCancel,
      child: AnimatedScale(
        scale: _pressing ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Container(
          decoration: BoxDecoration(
            color: color.withOpacity(.10),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: color.withOpacity(_pressing ? .90 : .55),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: _controller.value,
                          heightFactor: 1,
                          child: ColoredBox(color: color.withOpacity(.30)),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 18,
                    horizontal: 14,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      children: [
                        Icon(widget.icon, color: color, size: 32),
                        const SizedBox(height: 8),
                        Text(
                          widget.label,
                          style: TextStyle(
                            color: color,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Hold 1 sec',
                          style: TextStyle(color: muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
