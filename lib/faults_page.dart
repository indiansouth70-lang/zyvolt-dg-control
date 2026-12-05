import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'about_page.dart';
import 'app_theme.dart';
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
  FaultType('DG TRIP', 'DG stopped unexpectedly while running'),
  FaultType('MAINS SENSOR OPEN', 'Mains voltage sensor disconnected or open'),
  FaultType('DG SENSOR OPEN', 'DG voltage sensor disconnected or open'),
  FaultType('DG STOP FAIL', 'Stop command issued, DG still running'),
  FaultType('DG NO VOLTAGE', 'DG running with no output voltage sensed'),
  FaultType('DG LOW VOLTAGE', 'DG voltage below safe operating limit'),
  FaultType('DG HIGH VOLTAGE', 'DG voltage above safe operating limit'),
  FaultType('MAINS FAIL', 'Mains supply is not present', warning: true),
  FaultType(
    'MAINS VOLTAGE LOW',
    'Mains voltage below safe limit',
    warning: true,
  ),
  FaultType(
    'MAINS VOLTAGE HIGH',
    'Mains voltage above safe limit',
    warning: true,
  ),
];

FaultType? faultTypeByName(String name) {
  for (final f in kFaultTypes) {
    if (f.name == name) return f;
  }
  return null;
}

class FaultEntry {
  final FaultType type;
  final DateTime at;
  const FaultEntry(this.type, this.at);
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
final Map<String, ValueNotifier<List<HistoryItem>>> _historyStores = {};
final Map<String, Future<void>> _historyLoads = {};

ValueNotifier<List<FaultEntry>> faultStoreFor(String controllerId) {
  return _faultStores.putIfAbsent(
    controllerId,
    () => ValueNotifier<List<FaultEntry>>(<FaultEntry>[]),
  );
}

ValueNotifier<List<HistoryItem>> historyStoreFor(String controllerId) {
  return _historyStores.putIfAbsent(
    controllerId,
    () => ValueNotifier<List<HistoryItem>>(<HistoryItem>[]),
  );
}

void disposeFaultStoresFor(String controllerId) {
  _faultStores.remove(controllerId)?.dispose();
  _historyStores.remove(controllerId)?.dispose();
  _historyLoads.remove(controllerId);
}

String _historyKey(String controllerId) =>
    '${settingsKeyPrefix(controllerId)}history';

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
        .whereType<Map>()
        .map((e) => HistoryItem.fromJson(Map<String, dynamic>.from(e)))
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
  final store = faultStoreFor(controllerId);

  // Prevent duplicate active entries & duplicate history spam
  if (store.value.any((f) => f.type.name == type.name)) {
    return;
  }

  final now = DateTime.now();
  store.value = [FaultEntry(type, now), ...store.value];

  final hist = historyStoreFor(controllerId);
  var list = [HistoryItem(type.name, type.warning, now), ...hist.value];
  if (list.length > kMaxHistory) {
    list = list.sublist(0, kMaxHistory);
  }
  hist.value = list;
  await _saveHistory(controllerId);
}

void clearActiveFault(String controllerId, String faultName) {
  final store = faultStoreFor(controllerId);
  if (!store.value.any((f) => f.type.name == faultName)) return;
  store.value = store.value.where((f) => f.type.name != faultName).toList();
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
  int _logTab = 0; // 0 = Fault History, 1 = Activity Log

  ValueNotifier<List<FaultEntry>> get _store =>
      faultStoreFor(widget.controllerId);
  ValueNotifier<List<HistoryItem>> get _history =>
      historyStoreFor(widget.controllerId);
  ValueNotifier<List<DgEvent>> get _eventsNotifier =>
      DgHistoryStore.eventsNotifierFor(widget.controllerId);

  @override
  void initState() {
    super.initState();
    ensureHistoryLoaded(widget.controllerId);
    DgHistoryStore.loadEvents(
      widget.controllerId,
      legacyName: widget.controllerName,
    );
  }

  Future<void> _acknowledge() async {
    final ble = widget.ble;
    if (ble != null && ble.isReadyForControl) {
      final ok = await ble.sendCommand('FAULT:CLEAR');
      if (!ok) {
        if (mounted) {
          showAppSnack(
            context,
            'Controller did not accept clear command',
            isError: true,
          );
        }
        return;
      }
      await acknowledgeAlarms(widget.controllerId);
      await DgHistoryStore.addEvent(
        widget.controllerId,
        category: 'SYS',
        title: 'Alarms Acknowledged',
        detail: 'Cleared on controller',
      );
      if (mounted) showAppSnack(context, 'Alarms cleared on controller');
      return;
    }

    await acknowledgeAlarms(widget.controllerId);
    await DgHistoryStore.addEvent(
      widget.controllerId,
      category: 'SYS',
      title: 'Alarms Acknowledged',
      detail: 'Cleared locally (controller offline)',
    );
    if (mounted) {
      showAppSnack(context, 'Cleared locally (connect unit to reset hardware)');
    }
  }

  Future<void> _clearSelectedLog() async {
    if (_logTab == 0) {
      await clearHistory(widget.controllerId);
      if (mounted) showAppSnack(context, 'Fault history cleared');
    } else {
      await DgHistoryStore.clearEvents(widget.controllerId);
      if (mounted) showAppSnack(context, 'Activity log cleared');
    }
  }

  Future<void> _reportOnWhatsapp(
    List<FaultEntry> activeFaults,
    List<HistoryItem> recentHistory,
  ) async {
    final ble = widget.ble;
    final buf = StringBuffer()
      ..writeln('ZYVOLT DG Support Request')
      ..writeln('Controller: ${widget.controllerName}')
      ..writeln(
        'Link Status: ${(ble?.connected ?? false) ? 'Connected' : 'Offline'}',
      );

    if (ble != null && ble.hasTelemetry) {
      buf.writeln(
        'Telemetry: Mode=${ble.mode}, Engine=${ble.engineState}, Load=${ble.loadSource}, Mains=${ble.mainsVolt}V, DG=${ble.dgVolt}V',
      );
    }

    if (activeFaults.isNotEmpty) {
      buf.writeln('Active Faults:');
      for (final f in activeFaults) {
        buf.writeln('- ${f.type.name} (${formatTime(f.at)})');
      }
    } else if (recentHistory.isNotEmpty) {
      final last = recentHistory.first;
      buf.writeln('Last Recorded Fault: ${last.name} (${formatTime(last.at)})');
    } else {
      buf.writeln('Active Faults: None');
    }

    final uri = Uri.parse(
      'https://wa.me/${AboutPage.supportWhatsapp}?text=${Uri.encodeComponent(buf.toString())}',
    );
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        showAppSnack(context, 'Could not open WhatsApp', isError: true);
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(context, 'Could not open WhatsApp', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final listenables = <Listenable>[
      _store,
      _history,
      _eventsNotifier,
      if (widget.ble != null) widget.ble!,
    ];

    return AnimatedBuilder(
      animation: Listenable.merge(listenables),
      builder: (context, _) {
        final bool linkOn = widget.ble?.isReadyForControl ?? false;
        final int hwFaultCode = widget.ble?.faultCode ?? 0;
        final faults = _store.value;
        final items = _history.value;
        final events = _eventsNotifier.value;
        final alarmList = faults.where((f) => !f.type.warning).toList();
        final warningList = faults.where((f) => f.type.warning).toList();
        final ordered = [...alarmList, ...warningList];

        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Faults & Diagnostics',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.controllerName,
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (linkOn ? p.ok : p.textMuted).withAlpha(24),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: (linkOn ? p.ok : p.borderStrong),
                      ),
                    ),
                    child: Text(
                      linkOn ? 'LIVE' : 'OFFLINE',
                      style: TextStyle(
                        color: linkOn ? p.ok : p.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _countCard(p, 'Alarms', alarmList.length, p.danger),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _countCard(
                      p,
                      'Warnings',
                      warningList.length,
                      p.warning,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              HoldConfirmButton(
                label: 'Acknowledge Alarms',
                subtitle: 'Hold 1 sec to reset',
                icon: Icons.check_circle_outline_rounded,
                color: p.danger,
                enabled: alarmList.isNotEmpty || (linkOn && hwFaultCode != 0),
                onConfirmed: _acknowledge,
                onShortPress: () => showAppSnack(context, 'Hold for 1 second'),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.whatsapp,
                    side: BorderSide(color: p.whatsapp.withAlpha(140)),
                  ),
                  onPressed: () => _reportOnWhatsapp(ordered, items),
                  icon: const Icon(Icons.chat_bubble_outline, size: 17),
                  label: const Text('Send Diagnostics on WhatsApp'),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'ACTIVE STATUS',
                style: TextStyle(
                  color: p.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 8),
              if (ordered.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_outline_rounded,
                          color: p.ok, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'No active alarms or warnings.',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (final f in ordered) _faultTile(p, f),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 0,
                      label: Text('Faults (${items.length})'),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text('Activity (${events.length})'),
                    ),
                  ],
                  selected: {_logTab},
                  onSelectionChanged: (s) => setState(() => _logTab = s.first),
                ),
              ),
              const SizedBox(height: 10),
              HoldConfirmButton(
                label: _logTab == 0 ? 'Clear Fault History' : 'Clear Activity Log',
                subtitle: 'Hold 1 sec',
                icon: Icons.delete_sweep_outlined,
                color: p.accent,
                enabled: _logTab == 0 ? items.isNotEmpty : events.isNotEmpty,
                onConfirmed: _clearSelectedLog,
                onShortPress: () => showAppSnack(context, 'Hold for 1 second'),
              ),
              const SizedBox(height: 12),
              if (_logTab == 0) ...[
                if (items.isEmpty)
                  _emptyLogHint(p, 'No fault history recorded yet.')
                else
                  for (final h in items) _historyTile(p, h),
              ] else ...[
                if (events.isEmpty)
                  _emptyLogHint(p, 'No generator activity events recorded yet.')
                else
                  for (final e in events) _eventTile(p, e),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _emptyLogHint(AppPalette p, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        text,
        style: TextStyle(color: p.textMuted, fontSize: 12.5),
      ),
    );
  }

  Widget _countCard(AppPalette p, String label, int count, Color color) {
    final active = count > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active ? color.withAlpha(150) : p.border,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 28,
            decoration: BoxDecoration(
              color: active ? color : p.borderStrong,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$count',
                  style: kTabularStyle.copyWith(
                    color: active ? color : p.textPrimary,
                    fontSize: 22,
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

  Widget _faultTile(AppPalette p, FaultEntry f) {
    final color = f.type.warning ? p.warning : p.danger;
    final icon = f.type.warning
        ? Icons.info_outline_rounded
        : Icons.warning_amber_rounded;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(140)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f.type.name,
                  style: TextStyle(
                    color: color,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  f.type.meaning,
                  style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                ),
                const SizedBox(height: 3),
                Text(
                  formatTime(f.at),
                  style: kTabularStyle.copyWith(
                    color: p.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyTile(AppPalette p, HistoryItem h) {
    final color = h.warning ? p.warning : p.danger;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: h.ackAt != null ? 42 : 30,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.name,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatTime(h.at),
                  style: kTabularStyle.copyWith(
                    color: p.textMuted,
                    fontSize: 11,
                  ),
                ),
                if (h.ackAt != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Acknowledged ${formatTime(h.ackAt!)}',
                    style: kTabularStyle.copyWith(
                      color: p.info,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _eventTile(AppPalette p, DgEvent e) {
    final Color color;
    final IconData icon;
    switch (e.category) {
      case 'FAULT':
        color = p.danger;
        icon = Icons.warning_amber_rounded;
        break;
      case 'DG':
        color = p.ok;
        icon = Icons.power_settings_new_rounded;
        break;
      case 'MAINS':
        color = p.info;
        icon = Icons.bolt_rounded;
        break;
      case 'MODE':
        color = p.accent;
        icon = Icons.tune_rounded;
        break;
      default:
        color = p.textMuted;
        icon = Icons.info_outline_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                if (e.detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    e.detail,
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  e.formattedTime,
                  style: kTabularStyle.copyWith(
                    color: p.textMuted,
                    fontSize: 11,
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
