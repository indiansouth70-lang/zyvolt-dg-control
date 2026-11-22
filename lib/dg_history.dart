import 'dart:convert';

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
  static const int _maxEvents = 60;

  static String _keyEvents(String id) =>
      'zyvolt_events_${id.trim().toUpperCase()}';
  static String _keyService(String id) =>
      'zyvolt_service_${id.trim().toUpperCase()}';

  static Future<List<DgEvent>> loadEvents(String controllerName) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyEvents(controllerName));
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

  static Future<void> addEvent(
    String controllerName, {
    required String category,
    required String title,
    String detail = '',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = await loadEvents(controllerName);

    // Avoid duplicate spam within 5 seconds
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
      _keyEvents(controllerName),
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  }

  static Future<void> clearEvents(String controllerName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyEvents(controllerName));
  }

  static Future<DgServiceStats> loadServiceStats(String controllerName) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyService(controllerName));
    if (raw == null || raw.isEmpty) {
      return const DgServiceStats(totalRunSeconds: 0, lastServiceSeconds: 0);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return DgServiceStats.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return const DgServiceStats(totalRunSeconds: 0, lastServiceSeconds: 0);
  }

  static Future<DgServiceStats> _saveServiceStats(
    String controllerName,
    DgServiceStats stats,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyService(controllerName),
      jsonEncode(stats.toJson()),
    );
    return stats;
  }

  static Future<DgServiceStats> addRunSeconds(
    String controllerName,
    int deltaSeconds,
  ) async {
    if (deltaSeconds <= 0) return loadServiceStats(controllerName);
    final cur = await loadServiceStats(controllerName);
    return _saveServiceStats(
      controllerName,
      DgServiceStats(
        totalRunSeconds: cur.totalRunSeconds + deltaSeconds,
        lastServiceSeconds: cur.lastServiceSeconds,
        serviceIntervalHours: cur.serviceIntervalHours,
      ),
    );
  }

  static Future<DgServiceStats> markServiceCompleted(
    String controllerName,
  ) async {
    final cur = await loadServiceStats(controllerName);
    final updated = DgServiceStats(
      totalRunSeconds: cur.totalRunSeconds,
      lastServiceSeconds: cur.totalRunSeconds,
      serviceIntervalHours: cur.serviceIntervalHours,
    );
    await addEvent(
      controllerName,
      category: 'SYS',
      title: 'DG Service Completed',
      detail: 'Reset at ${cur.totalFormatted}',
    );
    return _saveServiceStats(controllerName, updated);
  }

  static Future<DgServiceStats> setServiceInterval(
    String controllerName,
    int hours,
  ) async {
    final safeHours = hours.clamp(10, 2000);
    final cur = await loadServiceStats(controllerName);
    return _saveServiceStats(
      controllerName,
      DgServiceStats(
        totalRunSeconds: cur.totalRunSeconds,
        lastServiceSeconds: cur.lastServiceSeconds,
        serviceIntervalHours: safeHours,
      ),
    );
  }
}
