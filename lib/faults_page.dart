import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'about_page.dart';
import 'ble_link.dart';
import 'controllers.dart';
import 'dg_history.dart';

class FaultType {
  final String name;
  final String meaning;
  final bool warning;

  const FaultType(this.name, this.meaning, {this.warning = false});
}

const List<FaultType> kFaultTypes = [
  FaultType('CRANK FAIL', 'All crank attempts used, DG did not start'),
  FaultType('DG STOP FAIL', 'Stop command given, DG still running'),
  FaultType('DG NO VOLTAGE', 'DG running but no voltage sensed'),
  FaultType('DG TRIP', 'DG stopped by itself while running'),
  FaultType('DG LOW VOLTAGE', 'DG voltage below the safe limit'),
  FaultType('DG HIGH VOLTAGE', 'DG voltage above the safe limit'),
  FaultType('MAINS FAIL', 'Mains supply is not present', warning: true),
  FaultType('MAINS VOLTAGE LOW', 'Mains voltage below the set limit', warning: true),
  FaultType('MAINS VOLTAGE HIGH', 'Mains voltage above the set limit', warning: true),
];

class FaultEntry {
  final FaultType type;
  final DateTime at;
  FaultEntry(this.type, this.at);
}

class HistoryItem {
  final String name;
  final bool warning;
  final DateTime at;
  final DateTime? ackAt;

  const HistoryItem(this.name, this.warning, this.at, {this.ackAt});

  HistoryItem withAck(DateTime when) =>
      HistoryItem(name, warning, at, ackAt: when);

  Map<String, dynamic> toJson() => {
        'n': name,
        'w': warning,
        't': at.millisecondsSinceEpoch,
        'a': ackAt?.millisecondsSinceEpoch,
      };

  factory HistoryItem.fromJson(Map<String, dynamic> json) {
    final a = json['a'];
    return HistoryItem(
      (json['n'] ?? '').toString(),
      json['w'] == true,
      DateTime.fromMillisecondsSinceEpoch((json['t'] as num).toInt()),
      ackAt: a == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch((a as num).toInt()),
    );
  }
}

const int kMaxHistory = 100;

String _two(int n) => n.toString().padLeft(2, '0');

String formatTime(DateTime d) =>
    '${_two(d.day)}-${_two(d.month)}-${d.year} ${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';

final Map<String, ValueNotifier<List<FaultEntry>>> _faultStores = {};

ValueNotifier<List<FaultEntry>> faultStoreFor(String controllerId) {
  return _faultStores.putIfAbsent(
    controllerId,
    () => ValueNotifier<List<FaultEntry>>(<FaultEntry>[]),
  );
}

final Map<String, ValueNotifier<List<HistoryItem>>> _historyStores = {};

ValueNotifier<List<HistoryItem>> historyStoreFor(String controllerId) {
  return _historyStores.putIfAbsent(
    controllerId,
    () => ValueNotifier<List<HistoryItem>>(<HistoryItem>[]),
  );
}

String _historyKey(String controllerId) =>
    '${settingsKeyPrefix(controllerId)}history';

final Map<String, Future<void>> _historyLoads = {};

Future<void> ensureHistoryLoaded(String controllerId) {
  return _historyLoads.putIfAbsent(
    controllerId,
    () => _loadHistory(controllerId),
  );
}

Future<void> _loadHistory(String controllerId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey(controllerId));
    if (raw == null || raw.isEmpty) return;
    final decoded = jsonDecode(raw) as List<dynamic>;
    historyStoreFor(controllerId).value = decoded
        .map((e) => HistoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  } catch (_) {}
}

Future<void> _saveHistory(String controllerId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final items = historyStoreFor(controllerId).value;
    if (items.isEmpty) {
      await prefs.remove(_historyKey(controllerId));
    } else {
      await prefs.setString(
        _historyKey(controllerId),
        jsonEncode(items.map((h) => h.toJson()).toList()),
      );
    }
  } catch (_) {}
}

Future<void> reportFault(String controllerId, FaultType type) async {
  await ensureHistoryLoaded(controllerId);
  final now = DateTime.now();
  final store = faultStoreFor(controllerId);
  if (!store.value.any((f) => f.type.name == type.name)) {
    store.value = [FaultEntry(type, now), ...store.value];
  }

  final hist = historyStoreFor(controllerId);
  var list = [HistoryItem(type.name, type.warning, now), ...hist.value];
  if (list.length > kMaxHistory) {
    list = list.sublist(0, kMaxHistory);
  }
  hist.value = list;
  await _saveHistory(controllerId);
}

Future<void> acknowledgeAlarms(String controllerId) async {
  await ensureHistoryLoaded(controllerId);
  final now = DateTime.now();
  final store = faultStoreFor(controllerId);
  final alarmNames =
      store.value.where((f) => !f.type.warning).map((f) => f.type.name).toList();
  store.value = store.value.where((f) => f.type.warning).toList();

  final hist = historyStoreFor(controllerId);
  final list = [...hist.value];
  for (final name in alarmNames) {
    final i = list.indexWhere((h) => h.name == name && h.ackAt == null);
    if (i >= 0) {
      list[i] = list[i].withAck(now);
    }
  }
  hist.value = list;
  await _saveHistory(controllerId);
}

Future<void> clearHistory(String controllerId) async {
  await ensureHistoryLoaded(controllerId);
  historyStoreFor(controllerId).value = <HistoryItem>[];
  await _saveHistory(controllerId);
}

class FaultsPage extends StatefulWidget {
  final String controllerId;
  final String controllerName;
  final BleLink? ble;

  const FaultsPage({
    super.key,
    required this.controllerId,
    required this.controllerName,
    this.ble,
  });

  @override
  State<FaultsPage> createState() => _FaultsPageState();
}

class _FaultsPageState extends State<FaultsPage> {
  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const green = Color(0xFF25D366);
  static const panel = Color(0xFF1B2D42);
  static const muted = Color(0xFF9FB0C2);
  static const red = Color(0xFFFF5964);
  static const amber = Color(0xFFFFC857);

  int _logTab = 0; // 0 = Fault History, 1 = DG Event Log
  List<DgEvent> _events = const [];

  ValueNotifier<List<FaultEntry>> get store =>
      faultStoreFor(widget.controllerId);
  ValueNotifier<List<HistoryItem>> get history =>
      historyStoreFor(widget.controllerId);

  @override
  void initState() {
    super.initState();
    ensureHistoryLoaded(widget.controllerId);
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    final list = await DgHistoryStore.loadEvents(widget.controllerId);
    if (mounted) {
      setState(() => _events = list);
    }
  }

  Future<void> _acknowledge() async {
    await acknowledgeAlarms(widget.controllerId);
    if (widget.ble != null && widget.ble!.connected) {
      final ok = await widget.ble!.sendCommand('FAULT:CLEAR');
      await DgHistoryStore.addEvent(
        widget.controllerId,
        category: 'SYS',
        title: 'Alarms Acknowledged',
        detail: ok ? 'Sent to controller' : 'Cleared on phone only',
      );
      await _loadEvents();
      if (mounted) {
        _snack(ok ? 'Alarms cleared' : 'Cleared on phone (command failed)');
      }
      return;
    }
    if (mounted) _snack('Alarms acknowledged');
  }

  Future<void> _clearSelectedLog() async {
    if (_logTab == 0) {
      await clearHistory(widget.controllerId);
      if (mounted) _snack('Fault history cleared');
    } else {
      await DgHistoryStore.clearEvents(widget.controllerId);
      await _loadEvents();
      if (mounted) _snack('Event log cleared');
    }
  }

  Future<void> _reportOnWhatsapp(
    List<FaultEntry> activeFaults,
    List<HistoryItem> recentHistory,
  ) async {
    final buf = StringBuffer()
      ..writeln('ZYVOLT DG Support Request')
      ..writeln('Controller: ${widget.controllerName}')
      ..writeln(
        'BLE Status: ${(widget.ble?.connected ?? false) ? 'Connected' : 'Offline'}',
      );

    if (activeFaults.isNotEmpty) {
      buf.writeln('Active Faults:');
      for (final f in activeFaults) {
        buf.writeln('- ${f.type.name} (${formatTime(f.at)})');
      }
    } else if (recentHistory.isNotEmpty) {
      final last = recentHistory.first;
      buf.writeln('Last Fault: ${last.name} (${formatTime(last.at)})');
    } else {
      buf.writeln('Active Faults: None');
    }

    final uri = Uri.parse(
      'https://wa.me/${AboutPage.supportWhatsapp}?text=${Uri.encodeComponent(buf.toString())}',
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      _snack('Could not open WhatsApp');
    }
  }

  void _snack(String text) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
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

  @override
  Widget build(BuildContext context) {
    final ble = widget.ble;
    return AnimatedBuilder(
      animation: Listenable.merge([store, history, if (ble != null) ble]),
      builder: (context, _) {
        final bool linkOn = ble?.connected ?? false;
        final faults = store.value;
        final items = history.value;
        final alarmList = faults.where((f) => !f.type.warning).toList();
        final warningList = faults.where((f) => f.type.warning).toList();
        final ordered = [...alarmList, ...warningList];

        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
            children: [
              const Text(
                'FAULTS & LOGS',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.controllerName,
                      style: const TextStyle(
                        color: orange,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (linkOn ? cyan : muted).withOpacity(.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: (linkOn ? cyan : muted).withOpacity(.35),
                      ),
                    ),
                    child: Text(
                      linkOn ? 'LIVE' : 'OFFLINE',
                      style: TextStyle(
                        color: linkOn ? cyan : muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _countCard('ALARMS', alarmList.length, red)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _countCard('WARNINGS', warningList.length, amber),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _HoldFillButton(
                label: 'ACKNOWLEDGE ALARMS',
                icon: Icons.check_circle_outline,
                color: red,
                enabled: alarmList.isNotEmpty ||
                    (linkOn && (widget.ble?.faultCode ?? 0) != 0),
                onConfirmed: _acknowledge,
                onShortPress: () => _snack('Hold for 1 second'),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: green,
                    side: BorderSide(color: green.withOpacity(.55)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _reportOnWhatsapp(ordered, items),
                  icon: const Icon(Icons.chat_rounded, size: 18),
                  label: const Text(
                    'REPORT FAULT ON WHATSAPP',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  child: faults.isEmpty
                      ? Container(
                          key: const ValueKey('no_faults'),
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: panel,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: Colors.white.withOpacity(.06),
                            ),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.check_circle_outline, color: cyan),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'No active faults.',
                                  style: TextStyle(color: muted, fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Column(
                          key: ValueKey('faults_${ordered.length}'),
                          children: [
                            for (int i = 0; i < ordered.length; i++)
                              _faultTile(ordered[i], i),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: _logTabButton(
                      title: 'FAULT HISTORY (${items.length})',
                      selected: _logTab == 0,
                      onTap: () => setState(() => _logTab = 0),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _logTabButton(
                      title: 'DG EVENTS (${_events.length})',
                      selected: _logTab == 1,
                      onTap: () {
                        setState(() => _logTab = 1);
                        _loadEvents();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _HoldFillButton(
                label: _logTab == 0 ? 'CLEAR FAULT HISTORY' : 'CLEAR EVENT LOG',
                icon: Icons.delete_sweep_outlined,
                color: orange,
                enabled: _logTab == 0 ? items.isNotEmpty : _events.isNotEmpty,
                onConfirmed: _clearSelectedLog,
                onShortPress: () => _snack('Hold for 1 second'),
              ),
              const SizedBox(height: 12),
              if (_logTab == 0)
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  child: items.isEmpty
                      ? const Align(
                          key: ValueKey('no_history'),
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'No fault history yet.',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ),
                        )
                      : Column(
                          key: ValueKey('hist_${items.length}'),
                          children: [
                            for (final h in items) _historyTile(h),
                          ],
                        ),
                )
              else
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  child: _events.isEmpty
                      ? const Align(
                          key: ValueKey('no_events'),
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'No DG activity events recorded yet.',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ),
                        )
                      : Column(
                          key: ValueKey('events_${_events.length}'),
                          children: [
                            for (final e in _events) _eventTile(e),
                          ],
                        ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _logTabButton({
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? orange.withOpacity(.16) : panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? orange.withOpacity(.65)
                : Colors.white.withOpacity(.08),
          ),
        ),
        child: Center(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? orange : muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
        ),
      ),
    );
  }

  Widget _eventTile(DgEvent e) {
    Color color;
    IconData icon;
    switch (e.category) {
      case 'FAULT':
        color = red;
        icon = Icons.warning_amber_rounded;
        break;
      case 'DG':
        color = green;
        icon = Icons.power_settings_new;
        break;
      case 'MAINS':
        color = cyan;
        icon = Icons.bolt;
        break;
      case 'MODE':
        color = orange;
        icon = Icons.tune;
        break;
      default:
        color = muted;
        icon = Icons.info_outline;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(.28)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                if (e.detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    e.detail,
                    style: const TextStyle(color: Colors.white, fontSize: 11.5),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  e.formattedTime,
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _countCard(String title, int count, Color color) {
    final bool active = count > 0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(active ? .12 : .07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(active ? .55 : .28)),
        boxShadow: active
            ? [
                BoxShadow(
                  color: color.withOpacity(.14),
                  blurRadius: 12,
                ),
              ]
            : const [],
      ),
      child: Row(
        children: [
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: 0, end: count),
            duration: const Duration(milliseconds: 300),
            builder: (context, val, _) => Text(
              '$val',
              style: TextStyle(
                color: color,
                fontSize: 26,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: muted,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
          ),
          if (active) _PulseAlertDot(color: color),
        ],
      ),
    );
  }

  Widget _faultTile(FaultEntry f, int index) {
    final Color color = f.type.warning ? amber : red;
    final IconData icon =
        f.type.warning ? Icons.info_outline : Icons.warning_amber_rounded;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 220 + (index * 50).clamp(0, 250)),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) {
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - v)),
            child: child,
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withOpacity(.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(.38)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    f.type.name,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    f.type.meaning,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    formatTime(f.at),
                    style: const TextStyle(color: muted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyTile(HistoryItem h) {
    final Color color = h.warning ? amber : red;
    final IconData icon =
        h.warning ? Icons.info_outline : Icons.warning_amber_rounded;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(.25)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.name,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatTime(h.at),
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
                if (h.ackAt != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Acknowledged ${formatTime(h.ackAt!)}',
                    style: const TextStyle(color: cyan, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseAlertDot extends StatefulWidget {
  final Color color;
  const _PulseAlertDot({required this.color});

  @override
  State<_PulseAlertDot> createState() => _PulseAlertDotState();
}

class _PulseAlertDotState extends State<_PulseAlertDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color,
            boxShadow: [
              BoxShadow(
                color: widget.color.withOpacity(0.35 + 0.55 * _c.value),
                blurRadius: 6 + 6 * _c.value,
                spreadRadius: 1.5 * _c.value,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HoldFillButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool enabled;
  final VoidCallback onConfirmed;
  final VoidCallback onShortPress;

  const _HoldFillButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.enabled,
    required this.onConfirmed,
    required this.onShortPress,
  });

  @override
  State<_HoldFillButton> createState() => _HoldFillButtonState();
}

class _HoldFillButtonState extends State<_HoldFillButton>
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
    if (!widget.enabled) return;
    _completed = false;
    setState(() => _pressing = true);
    _controller.forward(from: 0);
  }

  void _onUp() {
    if (!widget.enabled) return;
    setState(() => _pressing = false);
    if (_completed) {
      _completed = false;
      return;
    }
    _controller.reverse();
    widget.onShortPress();
  }

  void _onCancel() {
    if (mounted) setState(() => _pressing = false);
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
    return Opacity(
      opacity: widget.enabled ? 1 : .4,
      child: AnimatedScale(
        scale: _pressing ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: GestureDetector(
          onTapDown: (_) => _onDown(),
          onTapUp: (_) => _onUp(),
          onTapCancel: _onCancel,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: color.withOpacity(.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color.withOpacity(.55)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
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
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                      horizontal: 12,
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(widget.icon, color: color, size: 20),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                widget.label,
                                style: TextStyle(
                                  color: color,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Hold 1 sec',
                          style: TextStyle(color: muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
