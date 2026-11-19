import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ControllerInfo {
  final String id;
  String name;
  String code; // Saved customer pairing password (e.g. 8250536952)

  ControllerInfo({required this.id, required this.name, this.code = ''});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'code': code};

  factory ControllerInfo.fromJson(Map<String, dynamic> json) {
    return ControllerInfo(
      id: json['id'].toString(),
      name: (json['name'] ?? 'Controller').toString(),
      code: (json['code'] ?? '').toString(),
    );
  }
}

const int kMaxControllers = 20;
const String _kControllersKey = 'controllers_v1';

/// The list of controllers saved on this phone.
final ValueNotifier<List<ControllerInfo>> controllerStore =
    ValueNotifier<List<ControllerInfo>>(<ControllerInfo>[]);

/// Every controller keeps its own cached settings under its own key prefix.
String settingsKeyPrefix(String controllerId) => 'v3_${controllerId}_';

Future<void> loadControllers() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kControllersKey);
    if (raw == null || raw.isEmpty) {
      controllerStore.value = <ControllerInfo>[];
      return;
    }
    final decoded = jsonDecode(raw) as List<dynamic>;
    controllerStore.value = decoded
        .map((e) => ControllerInfo.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  } catch (_) {
    controllerStore.value = <ControllerInfo>[];
  }
}

Future<void> _saveControllers() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final text = jsonEncode(controllerStore.value.map((c) => c.toJson()).toList());
    await prefs.setString(_kControllersKey, text);
  } catch (_) {
    // If saving fails, the list still works until the app is closed.
  }
}

Future<ControllerInfo> addController(String name, String code) async {
  final info = ControllerInfo(
    id: DateTime.now().microsecondsSinceEpoch.toString(),
    name: name.trim(),
    code: code.trim(),
  );
  controllerStore.value = [...controllerStore.value, info];
  await _saveControllers();
  return info;
}

Future<void> renameController(String id, String newName) async {
  controllerStore.value = [
    for (final c in controllerStore.value)
      if (c.id == id) ControllerInfo(id: c.id, name: newName.trim(), code: c.code) else c,
  ];
  await _saveControllers();
}

Future<void> deleteController(String id) async {
  controllerStore.value = controllerStore.value.where((c) => c.id != id).toList();
  await _saveControllers();
  try {
    final prefs = await SharedPreferences.getInstance();
    final prefix = settingsKeyPrefix(id);
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith(prefix)) {
        await prefs.remove(key);
      }
    }
  } catch (_) {
    // Nothing else to clean up.
  }
}
