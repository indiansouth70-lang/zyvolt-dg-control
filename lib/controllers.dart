import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ControllerInfo {
  final String id;
  String name;
  String code; // Stored securely in Android Keystore, never in SharedPreferences

  ControllerInfo({required this.id, required this.name, this.code = ''});

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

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

const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
);

String _codeKey(String controllerId) => 'zyvolt_ctrl_code_$controllerId';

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
    final list = <ControllerInfo>[];
    bool migratedLegacyPlaintext = false;

    for (final entry in decoded) {
      final map = Map<String, dynamic>.from(entry as Map);
      final info = ControllerInfo.fromJson(map);
      final legacyCode = info.code.trim();

      String? storedCode;
      try {
        storedCode = await _secureStorage.read(key: _codeKey(info.id));
      } catch (_) {
        storedCode = null;
      }

      if (legacyCode.isNotEmpty) {
        if (storedCode == null || storedCode.isEmpty) {
          try {
            await _secureStorage.write(key: _codeKey(info.id), value: legacyCode);
            storedCode = legacyCode;
          } catch (_) {
            storedCode = legacyCode;
          }
        }
        migratedLegacyPlaintext = true;
      }

      info.code = (storedCode ?? '').trim();
      list.add(info);
    }

    controllerStore.value = list;

    if (migratedLegacyPlaintext) {
      await _saveControllersMetadata();
    }
  } catch (_) {
    controllerStore.value = <ControllerInfo>[];
  }
}

Future<void> _saveControllersMetadata() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final text = jsonEncode(
      controllerStore.value.map((c) => c.toJson()).toList(),
    );
    await prefs.setString(_kControllersKey, text);
  } catch (_) {
    // If saving fails, the list still works until the app is closed.
  }
}

Future<ControllerInfo> addController(String name, String code) async {
  final trimmedCode = code.trim();
  final info = ControllerInfo(
    id: DateTime.now().microsecondsSinceEpoch.toString(),
    name: name.trim(),
    code: trimmedCode,
  );
  controllerStore.value = [...controllerStore.value, info];
  try {
    if (trimmedCode.isNotEmpty) {
      await _secureStorage.write(key: _codeKey(info.id), value: trimmedCode);
    }
  } catch (_) {}
  await _saveControllersMetadata();
  return info;
}

Future<void> renameController(String id, String newName) async {
  controllerStore.value = [
    for (final c in controllerStore.value)
      if (c.id == id)
        ControllerInfo(id: c.id, name: newName.trim(), code: c.code)
      else
        c,
  ];
  await _saveControllersMetadata();
}

Future<void> deleteController(String id) async {
  controllerStore.value =
      controllerStore.value.where((c) => c.id != id).toList();
  await _saveControllersMetadata();
  try {
    await _secureStorage.delete(key: _codeKey(id));
  } catch (_) {}
  try {
    final prefs = await SharedPreferences.getInstance();
    final prefix = settingsKeyPrefix(id);
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith(prefix)) {
        await prefs.remove(key);
      }
    }
    // Must match DgHistoryStore._keyEvents / _keyService in dg_history.dart.
    final upperId = id.trim().toUpperCase();
    await prefs.remove('zyvolt_events_$upperId');
    await prefs.remove('zyvolt_service_$upperId');
  } catch (_) {
    // Nothing else to clean up.
  }
}
