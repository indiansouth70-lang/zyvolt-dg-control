import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dg_history.dart';

class ControllerInfo {
  final String id;
  final String name;
  final String code; // Stored securely in Android Keystore

  const ControllerInfo({
    required this.id,
    required this.name,
    this.code = '',
  });

  ControllerInfo copyWith({String? name, String? code}) {
    return ControllerInfo(
      id: id,
      name: name ?? this.name,
      code: code ?? this.code,
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory ControllerInfo.fromJson(Map<String, dynamic> json) {
    return ControllerInfo(
      id: (json['id'] ?? '').toString(),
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

final ValueNotifier<List<ControllerInfo>> controllerStore =
    ValueNotifier<List<ControllerInfo>>(<ControllerInfo>[]);

String settingsKeyPrefix(String controllerId) => 'v3_${controllerId}_';

bool controllerNameExists(String name, {String? excludeId}) {
  final target = name.trim().toLowerCase();
  if (target.isEmpty) return false;
  return controllerStore.value.any(
    (c) => c.id != excludeId && c.name.trim().toLowerCase() == target,
  );
}

Future<void> loadControllers() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kControllersKey);
    if (raw == null || raw.isEmpty) {
      controllerStore.value = <ControllerInfo>[];
      return;
    }

    final decoded = jsonDecode(raw);
    if (decoded is! List) return;

    final list = <ControllerInfo>[];
    bool migratedLegacyPlaintext = false;

    for (final entry in decoded) {
      if (entry is! Map) continue;
      final info = ControllerInfo.fromJson(Map<String, dynamic>.from(entry));
      if (info.id.isEmpty) continue;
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
            await _secureStorage.write(
              key: _codeKey(info.id),
              value: legacyCode,
            );
            storedCode = legacyCode;
          } catch (_) {
            storedCode = legacyCode;
          }
        }
        migratedLegacyPlaintext = true;
      }

      list.add(info.copyWith(code: (storedCode ?? '').trim()));
    }

    controllerStore.value = list;

    if (migratedLegacyPlaintext) {
      await _saveControllersMetadata();
    }
  } catch (_) {
    // Preserve existing state if transient read error happens
  }
}

Future<void> _saveControllersMetadata() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final text = jsonEncode(
      controllerStore.value.map((c) => c.toJson()).toList(),
    );
    await prefs.setString(_kControllersKey, text);
  } catch (_) {}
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
      if (c.id == id) c.copyWith(name: newName.trim()) else c,
  ];
  await _saveControllersMetadata();
}

Future<bool> updateControllerCode(String id, String newCode) async {
  final trimmed = newCode.trim();
  bool persisted = true;
  try {
    if (trimmed.isEmpty) {
      await _secureStorage.delete(key: _codeKey(id));
    } else {
      await _secureStorage.write(key: _codeKey(id), value: trimmed);
    }
  } catch (_) {
    persisted = false;
  }

  controllerStore.value = [
    for (final c in controllerStore.value)
      if (c.id == id) c.copyWith(code: trimmed) else c,
  ];
  return persisted;
}

Future<void> deleteController(String id) async {
  ControllerInfo? target;
  for (final c in controllerStore.value) {
    if (c.id == id) {
      target = c;
      break;
    }
  }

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
  } catch (_) {}

  await DgHistoryStore.deleteAllForController(
    id,
    legacyName: target?.name,
  );
}
