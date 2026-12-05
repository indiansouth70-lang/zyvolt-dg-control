import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DgEvent {
  final int timestampMs;
  final String category; // FAULT, DG, MAINS, MODE, SYS
  final String title;
  final String detail;

  const DgEvent({
    required this.timestampMs,
    required this.category,
    required this.title,
    this.detail = '',
  });

  Map<String, dynamic> toJson() => {
        't': timestampMs,
        'c': category,
        'm': title,
        'd': detail,
      };

  factory DgEvent.fromJson(Map<String, dynamic> j) => DgEvent(
        timestampMs: (j['t'] is num) ? (j['t'] as num).toInt() : 0,
        category: (j['c'] ?? 'SYS').toString(),
        title: (j['m'] ?? '').toString(),
        detail: (j['d'] ?? '').toString(),
      );

  String get formattedTime {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]}, $h12:$min $ampm';
  }
}

class DgServiceStats {
  final int totalRunSeconds;
  final int lastServiceSeconds;
  final int serviceIntervalHours;

  const DgServiceStats({
    required this.totalRunSeconds,
    required this.lastServiceSeconds,
    this.serviceIntervalHours = 250,
  });

  double get totalHours => totalRunSeconds / 3600.0;

  double get hoursSinceService =>
      ((totalRunSeconds - lastServiceSeconds).clamp(0, 1 << 30)) / 3600.0;

  double get hoursRemaining =>
      (serviceIntervalHours - hoursSinceService).clamp(0.0, 99999.0);

  double get progress => serviceIntervalHours <= 0
      ? 0.0
      : (hoursSinceService / serviceIntervalHours).clamp(0.0, 1.0);

  bool get isServiceDue => hoursSinceService >= serviceIntervalHours;

  String get totalFormatted {
    final hrs = totalRunSeconds ~/ 3600;
    final mins = (totalRunSeconds % 3600) ~/ 60;
    return '${hrs}h ${mins}m';
  }

  Map<String, dynamic> toJson() => {
        'runSec': totalRunSeconds,
        'srvSec': lastServiceSeconds,
        'intHrs': serviceIntervalHours,
      };

  factory DgServiceStats.fromJson(Map<String, dynamic> j) => DgServiceStats(
        totalRunSeconds: (j['runSec'] is num) ? (j['runSec'] as num).toInt() : 0,
        lastServiceSeconds:
            (j['srvSec'] is num) ? (j['srvSec'] as num).toInt() : 0,
        serviceIntervalHours:
            (j['intHrs'] is num) ? (j['intHrs'] as num).toInt() : 250,
      );
}

class DgHistoryStore {
  static const int _maxEvents = 80;

  static final Map<String, Future<void>> _eventLocks = {};
  static final Map<String, Future<void>> _statsLocks = {};
  static final Map<String, ValueNotifier<List<DgEvent>>> _eventNotifiers = {};
  static final Map<String, ValueNotifier<DgServiceStats>> _statsNotifiers = {};

  static String _norm(String id) => id.trim().toUpperCase();
  static String _keyEvents(String id) => 'zyvolt_events_${_norm(id)}';
  static String _keyService(String id) => 'zyvolt_service_${_norm(id)}';

  static ValueNotifier<List<DgEvent>> eventsNotifierFor(String controllerId) {
    return _eventNotifiers.putIfAbsent(
      _norm(controllerId),
      () => ValueNotifier<List<DgEvent>>(const []),
    );
  }

  static ValueNotifier<DgServiceStats> statsNotifierFor(String controllerId) {
    return _statsNotifiers.putIfAbsent(
      _norm(controllerId),
      () => ValueNotifier<DgServiceStats>(
        const DgServiceStats(totalRunSeconds: 0, lastServiceSeconds: 0),
      ),
    );
  }

  static Future<T> _serialized<T>(
    Map<String, Future<void>> locks,
    String key,
    Future<T> Function() action,
  ) {
    final prev = locks[key] ?? Future<void>.value();
    final completer = Completer<T>();
    locks[key] = prev.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  static Future<List<DgEvent>> _readEventsRaw(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((e) => DgEvent.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<DgEvent>> loadEvents(
    String controllerId, {
    String? legacyName,
  }) async {
    final idKey = _norm(controllerId);
    return _serialized(_eventLocks, idKey, () async {
      var list = await _readEventsRaw(_keyEvents(controllerId));
      if (list.isEmpty &&
          legacyName != null &&
          legacyName.trim().isNotEmpty &&
          _norm(legacyName) != idKey) {
        final legacy = await _readEventsRaw(_keyEvents(legacyName));
        if (legacy.isNotEmpty) {
          list = legacy;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _keyEvents(controllerId),
            jsonEncode(list.map((e) => e.toJson()).toList()),
          );
          await prefs.remove(_keyEvents(legacyName));
        }
      }
      eventsNotifierFor(controllerId).value = List.unmodifiable(list);
      return list;
    });
  }

  static Future<void> addEvent(
    String controllerId, {
    required String category,
    required String title,
    String detail = '',
  }) {
    final idKey = _norm(controllerId);
    return _serialized(_eventLocks, idKey, () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final list = await _readEventsRaw(_keyEvents(controllerId));

      if (list.isNotEmpty) {
        final top = list.first;
        if (top.category == category &&
            top.title == title &&
            (now - top.timestampMs).abs() < 5000) {
          return;
        }
      }

      list.insert(
        0,
        DgEvent(
          timestampMs: now,
          category: category,
          title: title,
          detail: detail,
        ),
      );
      if (list.length > _maxEvents) {
        list.removeRange(_maxEvents, list.length);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _keyEvents(controllerId),
        jsonEncode(list.map((e) => e.toJson()).toList()),
      );
      eventsNotifierFor(controllerId).value = List.unmodifiable(list);
    });
  }

  static Future<void> clearEvents(String controllerId) {
    final idKey = _norm(controllerId);
    return _serialized(_eventLocks, idKey, () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyEvents(controllerId));
      eventsNotifierFor(controllerId).value = const [];
    });
  }

  static Future<DgServiceStats?> _readStatsRaw(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return DgServiceStats.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  static Future<DgServiceStats> loadServiceStats(
    String controllerId, {
    String? legacyName,
  }) {
    final idKey = _norm(controllerId);
    return _serialized(_statsLocks, idKey, () async {
      var stats = await _readStatsRaw(_keyService(controllerId));
      if (stats == null &&
          legacyName != null &&
          legacyName.trim().isNotEmpty &&
          _norm(legacyName) != idKey) {
        final legacy = await _readStatsRaw(_keyService(legacyName));
        if (legacy != null) {
          stats = legacy;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _keyService(controllerId),
            jsonEncode(stats.toJson()),
          );
          await prefs.remove(_keyService(legacyName));
        }
      }
      final resolved = stats ??
          const DgServiceStats(totalRunSeconds: 0, lastServiceSeconds: 0);
      statsNotifierFor(controllerId).value = resolved;
      return resolved;
    });
  }

  static Future<DgServiceStats> _writeStats(
    String controllerId,
    DgServiceStats stats,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyService(controllerId),
      jsonEncode(stats.toJson()),
    );
    statsNotifierFor(controllerId).value = stats;
    return stats;
  }

  static Future<DgServiceStats> addRunSeconds(
    String controllerId,
    int deltaSeconds,
  ) {
    final idKey = _norm(controllerId);
    return _serialized(_statsLocks, idKey, () async {
      final cur = await _readStatsRaw(_keyService(controllerId)) ??
          const DgServiceStats(totalRunSeconds: 0, lastServiceSeconds: 0);
      if (deltaSeconds <= 0) return cur;
      return _writeStats(
        controllerId,
        DgServiceStats(
          totalRunSeconds: cur.totalRunSeconds + deltaSeconds,
          lastServiceSeconds: cur.lastServiceSeconds,
          serviceIntervalHours: cur.serviceIntervalHours,
        ),
      );
    });
  }

  static Future<DgServiceStats> markServiceCompleted(String controllerId) async {
    final idKey = _norm(controllerId);
    final updated = await _serialized(_statsLocks, idKey, () async {
      final cur = await _readStatsRaw(_keyService(controllerId)) ??
          const DgServiceStats(totalRunSeconds: 0, lastServiceSeconds: 0);
      return _writeStats(
        controllerId,
        DgServiceStats(
          totalRunSeconds: cur.totalRunSeconds,
          lastServiceSeconds: cur.totalRunSeconds,
          serviceIntervalHours: cur.serviceIntervalHours,
        ),
      );
    });
    await addEvent(
      controllerId,
      category: 'SYS',
      title: 'DG Service Completed',
      detail: 'Reset at ${updated.totalFormatted}',
    );
    return updated;
  }

  static Future<DgServiceStats> setServiceInterval(
    String controllerId,
    int hours,
  ) {
    final idKey = _norm(controllerId);
    return _serialized(_statsLocks, idKey, () async {
      final safeHours = hours.clamp(10, 2000);
      final cur = await _readStatsRaw(_keyService(controllerId)) ??
          const DgServiceStats(totalRunSeconds: 0, lastServiceSeconds: 0);
      return _writeStats(
        controllerId,
        DgServiceStats(
          totalRunSeconds: cur.totalRunSeconds,
          lastServiceSeconds: cur.lastServiceSeconds,
          serviceIntervalHours: safeHours,
        ),
      );
    });
  }

  static Future<void> deleteAllForController(
    String controllerId, {
    String? legacyName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyEvents(controllerId));
    await prefs.remove(_keyService(controllerId));
    if (legacyName != null && legacyName.trim().isNotEmpty) {
      await prefs.remove(_keyEvents(legacyName));
      await prefs.remove(_keyService(legacyName));
    }
    final key = _norm(controllerId);
    _eventNotifiers.remove(key)?.dispose();
    _statsNotifiers.remove(key)?.dispose();
    _eventLocks.remove(key);
    _statsLocks.remove(key);
  }
}
