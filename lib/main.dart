import 'package:flutter/material.dart';

import 'about_page.dart';
import 'ble_link.dart';
import 'controller_list_page.dart';
import 'controllers.dart';
import 'faults_page.dart';
import 'settings_page.dart';
import 'splash_page.dart';

void main() => runApp(const ZyvoltApp());

const String kLogoPath = 'file_000000003ec48208af56d581a069948c.png';

void openControllerPage(BuildContext context, ControllerInfo controller) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => RootShell(controller: controller)),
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

  int _lastFaultCode = 0;
  bool? _lastMainsPresent;
  String _lastEngineState = 'OFF';

  @override
  void initState() {
    super.initState();
    _ble = BleLink(widget.controller.name);
    _ble.addListener(_syncUnoFaults);
  }

  void _syncUnoFaults() {
    if (!_ble.connected || !_ble.hasTelemetry) {
      _lastFaultCode = 0;
      _lastMainsPresent = null;
      _lastEngineState = 'OFF';
      return;
    }

    final id = widget.controller.id;

    if (_ble.faultCode != _lastFaultCode) {
      if (_ble.faultCode == 1) {
        reportFault(id, kFaultTypes[0]); // CRANK FAIL
      } else if (_ble.faultCode == 2) {
        reportFault(id, kFaultTypes[3]); // DG TRIP
      } else if (_ble.faultCode == 0 && _lastFaultCode != 0) {
        acknowledgeAlarms(id);
      }
      _lastFaultCode = _ble.faultCode;
    }

    if (_ble.engineState == 'STOP_REST' && _lastEngineState != 'STOP_REST') {
      reportFault(id, kFaultTypes[1]); // DG STOP FAIL
    }
    _lastEngineState = _ble.engineState;

    if (_lastMainsPresent == true && !_ble.mainsPresent) {
      reportFault(id, kFaultTypes[6]); // MAINS FAIL warning
    } else if (_ble.mainsPresent) {
      final store = faultStoreFor(id);
      if (store.value.any((f) => f.type.name == 'MAINS FAIL')) {
        store.value = store.value.where((f) => f.type.name != 'MAINS FAIL').toList();
      }
    }
    _lastMainsPresent = _ble.mainsPresent;
  }

  @override
  void dispose() {
    _ble.removeListener(_syncUnoFaults);
    _ble.dispose();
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
  final VoidCallback onSecretUnlock;
  final VoidCallback onOpenFaults;

  const DashboardScreen({
    super.key,
    required this.controller,
    required this.ble,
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
        content: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _onLogoTap() {
    final now = DateTime.now();
    if (_lastLogoTap == null || now.difference(_lastLogoTap!) > const Duration(seconds: 2)) {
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
      _showSnack('Connect ESP32 Bluetooth first');
      return;
    }
    final ok = await _ble.sendCommand(cmd);
    if (!mounted) return;
    _showSnack(ok ? '$label sent to ${widget.controller.name}' : 'Failed to send $label');
  }

  Future<void> _confirmModeChange(bool newAuto) async {
    if (!_ble.connected) {
      _showSnack('Connect ESP32 Bluetooth first');
      return;
    }
    if (_ble.hasTelemetry && newAuto == _ble.isAutoMode) return;

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Change mode? (${widget.controller.name})'),
        content: Text('Switch controller to ${newAuto ? 'AUTO' : 'MANUAL'} mode?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.black),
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

  String _engineLabel(BleLink ble) {
    if (!ble.connected) return 'DISCONNECTED';
    if (!ble.hasTelemetry) return 'WAITING DATA...';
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
      case 'STOP_REST':
        return 'STOPPING';
      default:
        return 'STOPPED';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _ble,
      builder: (context, _) {
        return ValueListenableBuilder<List<FaultEntry>>(
          valueListenable: faultStoreFor(widget.controller.id),
          builder: (context, faults, _) {
            final alarmList = faults.where((f) => !f.type.warning).toList();
            final warningList = faults.where((f) => f.type.warning).toList();
            final FaultType? top = alarmList.isNotEmpty
                ? alarmList.first.type
                : (warningList.isNotEmpty ? warningList.first.type : null);

            final bool isLive = _ble.connected;
            final bool hasData = isLive && _ble.hasTelemetry;
            final bool isRunning = hasData && _ble.isDgRunning;
            final int totalFaults = alarmList.length;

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
                              child: const Icon(Icons.bolt, color: orange, size: 26),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ZYVOLT', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 2)),
                            Text('DG CONTROL SYSTEM', style: TextStyle(fontSize: 10, color: muted, letterSpacing: 1.7)),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AboutPage())),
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
                          style: const TextStyle(color: orange, fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 1.2),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: (isLive ? green : muted).withOpacity(.14),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: (isLive ? green : muted).withOpacity(.55)),
                        ),
                        child: Text(
                          isLive ? 'LIVE BLE' : 'OFFLINE',
                          style: TextStyle(
                            color: isLive ? green : muted,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (top != null) _faultBanner(top, faults.length),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1B2D42), Color(0xFF111E2D)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: (hasData && _ble.faultCode != 0 ? red : orange).withOpacity(.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('GENERATOR STATUS', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Container(
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                color: !isLive
                                    ? muted
                                    : (hasData && _ble.faultCode != 0)
                                        ? red
                                        : isRunning
                                            ? green
                                            : orange,
                                shape: BoxShape.circle,
                                boxShadow: isRunning ? [BoxShadow(color: green.withOpacity(.55), blurRadius: 12)] : [],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _engineLabel(_ble),
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                              ),
                            ),
                            const Icon(Icons.electric_bolt, color: orange, size: 28),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          hasData
                              ? 'System: ${_ble.systemText}  •  Mode: ${_ble.mode}'
                              : 'Connect ESP32 Bluetooth below to read live status and send commands.',
                          style: const TextStyle(color: muted, fontSize: 12, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _lcdCard(hasData),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _statusCard(
                          'MAINS',
                          hasData
                              ? '${_ble.mainsVolt} V • ${_ble.mainsPresent ? "OK" : "FAIL"}'
                              : 'NOT CONNECTED',
                          Icons.power,
                          hasData && _ble.mainsPresent ? green : orange,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _statusCard(
                          'DG VOLTAGE',
                          hasData
                              ? '${_ble.dgVolt} V • ${_ble.dgPresent ? "ON" : "OFF"}'
                              : '-- V',
                          Icons.speed,
                          cyan,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _metricCard('FREQUENCY', '-- Hz', Icons.graphic_eq, cyan)),
                      const SizedBox(width: 10),
                      Expanded(child: _metricCard('BATTERY', '-- V', Icons.battery_charging_full, orange)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _metricCard('RUNNING HOURS', '-- h', Icons.timer_outlined, cyan)),
                      const SizedBox(width: 10),
                      Expanded(child: _metricCard('FAULT COUNT', '$totalFaults', Icons.warning_amber_rounded, red)),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text('CONTROL PANEL', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: HoldActionButton(
                          label: 'START',
                          icon: Icons.play_arrow_rounded,
                          color: orange,
                          onConfirmed: () {
                            if (hasData && _ble.isAutoMode) {
                              _showSnack('Switch to MANUAL mode to START manually');
                              return;
                            }
                            _sendControlCommand('DG:START', 'START');
                          },
                          onShortPress: () => _showSnack('Hold the button for 1 second'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: HoldActionButton(
                          label: 'STOP',
                          icon: Icons.stop_rounded,
                          color: red,
                          onConfirmed: () {
                            if (hasData && _ble.isAutoMode) {
                              _showSnack('Switch to MANUAL mode to STOP manually');
                              return;
                            }
                            _sendControlCommand('DG:STOP', 'STOP');
                          },
                          onShortPress: () => _showSnack('Hold the button for 1 second'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white.withOpacity(.06))),
                    child: Row(
                      children: [
                        const Icon(Icons.tune, color: cyan, size: 25),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('CONTROL MODE', style: TextStyle(fontSize: 11, color: muted, letterSpacing: 1.2)),
                              SizedBox(height: 4),
                              Text('AUTO / MANUAL', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
                            textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                            visualDensity: VisualDensity.compact,
                          ),
                          onSelectionChanged: (selection) => _confirmModeChange(selection.first),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _bluetoothCard(),
                  const SizedBox(height: 18),
                  const Center(child: Text('ZYVOLT ELECTRICAL  •  VERSION 1.0.0', style: TextStyle(color: Color(0xFF6F8296), fontSize: 9, letterSpacing: 1))),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _bluetoothCard() {
    final bool on = _ble.connected;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(on ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                  color: on ? cyan : muted, size: 27),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('ESP32 BLUETOOTH', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(_ble.status, style: const TextStyle(color: muted, fontSize: 12, height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _ble.busy ? null : (on ? _ble.disconnect : _ble.connect),
                style: OutlinedButton.styleFrom(foregroundColor: cyan, side: const BorderSide(color: cyan)),
                child: Text(_ble.busy ? 'WAIT...' : (on ? 'DISCONNECT' : 'CONNECT')),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Scanning for BLE device named "${widget.controller.name}".',
            style: const TextStyle(color: muted, fontSize: 10, height: 1.4),
          ),
          if (on || _ble.updates > 0) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('LAST PACKET RECEIVED', style: TextStyle(color: muted, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
                if (on)
                  TextButton(
                    onPressed: () => _sendControlCommand('SYS:STATUS', 'Status Refresh'),
                    child: const Text('REFRESH', style: TextStyle(fontSize: 11, color: cyan)),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0F1B29),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _ble.lastLine,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: cyan, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 6),
            Text('Updates received: ${_ble.updates}', style: const TextStyle(color: muted, fontSize: 10)),
          ],
        ],
      ),
    );
  }

  Widget _faultBanner(FaultType t, int total) {
    final Color color = t.warning ? amber : red;
    final IconData icon = t.warning ? Icons.info_outline : Icons.warning_amber_rounded;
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
            Icon(icon, color: color, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${t.name}$extra', style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 1)),
                  const SizedBox(height: 3),
                  Text(t.meaning, style: const TextStyle(color: Colors.white, fontSize: 12)),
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
              Text('CONTROLLER DISPLAY', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          _lcdRow('MODE', hasData ? _ble.mode : '--', Colors.white),
          _lcdRow('LOAD', hasData ? _ble.loadSource : '--', Colors.white),
          _lcdRow('VOLTAGE', hasData ? '${_ble.activeVolt} V' : '-- V', Colors.white),
          _lcdRow('SYSTEM', hasData ? _ble.systemText : 'OFFLINE', systemColor),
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
            child: Text(label, style: const TextStyle(color: muted, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: Text(value, style: TextStyle(color: valueColor, fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 1)),
          ),
        ],
      ),
    );
  }

  Widget _statusCard(String title, String value, IconData icon, Color accent) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white.withOpacity(.06))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 23),
          const SizedBox(height: 13),
          Text(title, style: const TextStyle(color: muted, fontSize: 10, letterSpacing: 1.1, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _metricCard(String title, String value, IconData icon, Color accent) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withOpacity(.06))),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: muted, fontSize: 9, letterSpacing: .7, fontWeight: FontWeight.bold)),
                const SizedBox(height: 5),
                Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ],
      ),
    );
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

class _HoldActionButtonState extends State<HoldActionButton> with SingleTickerProviderStateMixin {
  static const muted = Color(0xFF9FB0C2);

  late final AnimationController _controller;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _completed = true;
          widget.onConfirmed();
          _controller.reset();
        }
      });
  }

  void _onDown() {
    _completed = false;
    _controller.forward(from: 0);
  }

  void _onUp() {
    if (_completed) {
      _completed = false;
      return;
    }
    _controller.reverse();
    widget.onShortPress();
  }

  void _onCancel() {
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
      child: Container(
        decoration: BoxDecoration(
          color: color.withOpacity(.10),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(.55)),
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
                        child: ColoredBox(color: color.withOpacity(.28)),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    children: [
                      Icon(widget.icon, color: color, size: 32),
                      const SizedBox(height: 8),
                      Text(widget.label, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                      const SizedBox(height: 4),
                      const Text('Hold 1 sec', style: TextStyle(color: muted, fontSize: 10)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
