import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/controller_models.dart';
import '../utils/haptics.dart';

enum PinAuthStatus { ok, badPin, locked, noPinSet, notConnected, timeout }

class PinAuthResult {
  final PinAuthStatus status;
  final String message;

  const PinAuthResult(this.status, this.message);
}

enum PairStatus {
  ok,
  invalidInput,
  permissionDenied,
  bluetoothOff,
  notFound,
  wrongPassword,
  locked,
  incompatible,
  timeout,
  failed,
}

class PairResult {
  final PairStatus status;
  final String message;

  const PairResult(this.status, this.message);
}

enum _SaveAckStatus { saved, error, authFailed, timeout }

class SavedController {
  final String deviceId;
  final String bleName;
  final String customName;

  const SavedController({
    required this.deviceId,
    required this.bleName,
    required this.customName,
  });

  SavedController copyWith({String? customName, String? bleName}) {
    return SavedController(
      deviceId: deviceId,
      bleName: bleName ?? this.bleName,
      customName: customName ?? this.customName,
    );
  }

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'bleName': bleName,
        'customName': customName,
      };

  factory SavedController.fromJson(Map<String, dynamic> map) {
    final ble = (map['bleName'] ?? '').toString().trim();
    final custom = (map['customName'] ?? '').toString().trim();
    return SavedController(
      deviceId: (map['deviceId'] ?? '').toString().trim(),
      bleName: ble,
      customName: custom.isNotEmpty ? custom : ble,
    );
  }
}

class BleControllerService extends ChangeNotifier {
  static const String serviceUuid = '4fafc201-1fb5-459e-8fcc-c5c9c331914b';
  static const String txCharUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a9';
  static const String rxCharUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a8';
  static const String otaVersionUrl =
      'https://raw.githubusercontent.com/indiansouth70-lang/zyvolt-updates/main/version.json';
  static const String _trustedOtaHost = 'github.com';
  static const String _trustedOtaPathPrefix =
      '/indiansouth70-lang/zyvolt-updates/releases/download/';
  static const Set<String> _trustedOtaRedirectHosts = {
    'github.com',
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
  };
  static const int _maxRxBufferChars = 4096;
  static const int _maxEventLogs = 80;
  static const int _maxReconnectAttempts = 6;
  static const String _noControllerLabel = 'No Controller';

  static const String _prefLastDeviceId = 'zynvo_last_device_id';
  static const String _prefLastDeviceName = 'zynvo_last_device_name';
  static const String _prefLegacySavedControllers = 'zynvo_saved_controllers_v1';
  static const String _prefSavedControllers = 'zynvo_saved_controllers_v2';
  static const String _prefEventLogs = 'zynvo_event_logs_v1';
  static const String _securePassPrefix = 'zynvo_pair_pass_';

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  ControllerTelemetry _telemetry = ControllerTelemetry.offline();
  ControllerTelemetry get telemetry => _telemetry;

  bool _hasLoadedSavedData = false;
  bool get hasLoadedSavedData => _hasLoadedSavedData;

  bool _paired = false;
  bool get paired => _paired;

  bool _pairRejected = false;
  bool get pairRejected => _pairRejected;

  List<SavedController> _savedControllers = [];
  List<SavedController> get savedControllers =>
      List.unmodifiable(_savedControllers);

  String? _connectedDeviceId;
  String? get connectedDeviceId => _connectedDeviceId;

  String? _lastDeviceId;
  String? get lastDeviceId => _lastDeviceId;

  List<ControllerParam> _autoTimers = ZynvoDefaults.autoTimers();
  List<ControllerParam> get autoTimers => List.unmodifiable(_autoTimers);

  List<ControllerParam> _manualTimers = ZynvoDefaults.manualTimers();
  List<ControllerParam> get manualTimers => List.unmodifiable(_manualTimers);

  List<ControllerParam> _limitParams = ZynvoDefaults.limitParams();
  List<ControllerParam> get limitParams => List.unmodifiable(_limitParams);

  // Preserves hidden "DG Run Detect Delay" when talking to 9/8-field firmware.
  bool _usesLegacy9AutoFormat = false;
  bool _usesLegacy8ManFormat = false;
  int _autoRunDetectDelay = 3;
  int _manualRunDetectDelay = 3;

  bool _openWireProtection = true;
  bool get openWireProtection => _openWireProtection;

  bool _faultBuzzerAlarm = true;
  bool get faultBuzzerAlarm => _faultBuzzerAlarm;

  static const int _settingsAutoLockTotalSeconds = 120;
  static const int _staleTelemetryThresholdSeconds = 10;

  bool _settingsUnlocked = false;
  bool get settingsUnlocked => _settingsUnlocked;

  int _settingsAutoLockSeconds = _settingsAutoLockTotalSeconds;
  int get settingsAutoLockSeconds => _settingsAutoLockSeconds;

  bool _hasUnsavedSettingsChanges = false;
  bool get hasUnsavedSettingsChanges => _hasUnsavedSettingsChanges;

  List<ControllerParam>? _savedAutoSnapshot;
  List<ControllerParam>? _savedManualSnapshot;
  List<ControllerParam>? _savedLimitSnapshot;
  bool? _savedOpenWireSnapshot;
  bool? _savedBuzzerSnapshot;
  int _savedAutoRunDetectSnapshot = 3;
  int _savedManualRunDetectSnapshot = 3;

  DateTime? _lastTelemetryAt;
  DateTime? _connectedAt;
  bool _isTelemetryStale = false;
  bool get isTelemetryStale => _telemetry.connected && _isTelemetryStale;

  int get telemetryAgeSeconds {
    final ref = _lastTelemetryAt ?? _connectedAt;
    if (!_telemetry.connected || ref == null) return 0;
    return DateTime.now().difference(ref).inSeconds;
  }

  DateTime? _lastFaultAt;
  DateTime? get lastFaultAt => _lastFaultAt;
  String? get lastFaultTimeString {
    final dt = _lastFaultAt;
    if (dt == null) return null;
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String? _sessionVerifiedPin;
  String? get sessionVerifiedPin => _sessionVerifiedPin;

  bool _isScanning = false;
  bool get isScanning => _isScanning;

  bool _isConnecting = false;
  bool get isConnecting => _isConnecting;

  bool _isSavingSettings = false;
  bool get isSavingSettings => _isSavingSettings;

  bool _isUpdatingPin = false;
  bool get isUpdatingPin => _isUpdatingPin;

  String _lastDeviceName = _noControllerLabel;
  String get lastDeviceName => _lastDeviceName;

  final List<ScanResult> _scanResults = [];
  List<ScanResult> get scanResults => List.unmodifiable(_scanResults);

  final List<ControllerEventLog> _events = [];
  List<ControllerEventLog> get events => List.unmodifiable(_events);

  List<ControllerEventLog> get faultLogs =>
      _events.where((e) => e.isFault).toList(growable: false);

  BluetoothDevice? _device;
  BluetoothCharacteristic? _txChar;
  BluetoothCharacteristic? _rxChar;

  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<List<int>>? _rxSub;
  Timer? _rssiTimer;
  Timer? _watchdogTimer;
  Timer? _settingsAutoLockTimer;
  Timer? _reconnectTimer;

  bool _disposed = false;
  bool _manualDisconnect = false;
  int _reconnectAttempts = 0;

  String _rxBuffer = '';
  int _lastFaultCode = 0;
  String? _lastFaultDeviceId;

  Completer<String?>? _chalCompleter;
  Completer<PairResult>? _pairCompleter;
  Completer<PinAuthResult>? _authCompleter;
  Completer<bool>? _pinChangeCompleter;
  Completer<_SaveAckStatus>? _settingsSaveCompleter;

  String? _toastMessage;
  String? get toastMessage => _toastMessage;
  int _toastNonce = 0;
  int get toastNonce => _toastNonce;

  BleControllerService({bool autoLoad = true}) {
    if (autoLoad) {
      _loadSavedData();
    }
  }

  /// Strict case-sensitive exact match against BLE platformName or advName.
  static bool exactNameMatches(
    String expectedName, {
    required String platformName,
    required String advName,
  }) {
    final target = expectedName.trim();
    if (target.isEmpty) return false;
    return platformName.trim() == target || advName.trim() == target;
  }

  Future<void> _saveControllerPassword(String deviceId, String password) async {
    try {
      await _secureStorage.write(
        key: '$_securePassPrefix$deviceId',
        value: password,
      );
    } catch (_) {}
  }

  Future<String?> _readControllerPassword(String deviceId) async {
    try {
      return await _secureStorage.read(key: '$_securePassPrefix$deviceId');
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteControllerPassword(String deviceId) async {
    try {
      await _secureStorage.delete(key: '$_securePassPrefix$deviceId');
    } catch (_) {}
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _loadSavedData() async {
    final prefs = await SharedPreferences.getInstance();
    if (_disposed) return;

    // One-time cleanup: purge pre-v2.0.2 unverified saved controller entries.
    if (prefs.containsKey(_prefLegacySavedControllers)) {
      await prefs.remove(_prefLegacySavedControllers);
    }

    final rawList = prefs.getString(_prefSavedControllers);
    final loaded = <SavedController>[];
    if (rawList != null && rawList.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawList);
        if (decoded is List<dynamic>) {
          final candidates = decoded
              .whereType<Map<String, dynamic>>()
              .map(SavedController.fromJson)
              .where((c) => c.deviceId.isNotEmpty && c.bleName.isNotEmpty);
          for (final unit in candidates) {
            final pw = await _readControllerPassword(unit.deviceId);
            if (pw != null && pw.trim().isNotEmpty) {
              loaded.add(unit);
            }
          }
        }
      } catch (_) {}
    }
    _savedControllers = loaded;
    if (_savedControllers.isEmpty) {
      await prefs.remove(_prefLastDeviceId);
      await prefs.remove(_prefLastDeviceName);
      await prefs.remove(_prefSavedControllers);
    }

    final rawEvents = prefs.getString(_prefEventLogs);
    if (rawEvents != null && rawEvents.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawEvents);
        if (decoded is List<dynamic>) {
          _events
            ..clear()
            ..addAll(
              decoded
                  .whereType<Map<String, dynamic>>()
                  .map(ControllerEventLog.fromJson)
                  .take(_maxEventLogs),
            );
        }
      } catch (_) {}
    }

    final savedId = prefs.getString(_prefLastDeviceId);
    final savedName = prefs.getString(_prefLastDeviceName);

    if (savedId != null &&
        savedId.isNotEmpty &&
        _savedControllers.any((c) => c.deviceId == savedId)) {
      _lastDeviceId = savedId;
      _lastDeviceName = (savedName != null && savedName.trim().isNotEmpty)
          ? savedName.trim()
          : _savedControllers
              .firstWhere((c) => c.deviceId == savedId)
              .customName;
    } else if (_savedControllers.isNotEmpty) {
      _lastDeviceId = _savedControllers.first.deviceId;
      _lastDeviceName = _savedControllers.first.customName;
    } else {
      _lastDeviceId = null;
      _lastDeviceName = _noControllerLabel;
    }

    _telemetry = _telemetry.copyWith(deviceName: _lastDeviceName);
    _hasLoadedSavedData = true;
    _safeNotify();

    // Silent auto-reconnect only if permissions are already granted and BT is on.
    unawaited(_trySilentStartupReconnect());
  }

  Future<void> _trySilentStartupReconnect() async {
    if (_disposed || _manualDisconnect || _pairRejected || _lastDeviceId == null) {
      return;
    }
    if (_telemetry.connected || _isConnecting) return;

    try {
      final hasPerm = await hasBlePermissions();
      if (!hasPerm) return;

      final state = await _waitForAdapterState();
      if (state != BluetoothAdapterState.on || _disposed) return;

      final idx =
          _savedControllers.indexWhere((c) => c.deviceId == _lastDeviceId);
      if (idx < 0) return;

      final unit = _savedControllers[idx];
      final savedPassword = await _readControllerPassword(unit.deviceId);
      await connectToDevice(
        BluetoothDevice.fromId(unit.deviceId),
        customName: unit.customName,
        fallbackBleName: unit.bleName,
        pairPassword: savedPassword,
        silentOnFailure: true,
      );
    } catch (_) {}
  }

  Future<void> _persistSavedControllers() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded =
        jsonEncode(_savedControllers.map((c) => c.toJson()).toList());
    await prefs.setString(_prefSavedControllers, encoded);
  }

  Future<void> _persistEvents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_events.map((e) => e.toJson()).toList());
      await prefs.setString(_prefEventLogs, encoded);
    } catch (_) {}
  }

  Future<void> clearEventLogs({bool faultsOnly = false}) async {
    if (faultsOnly) {
      _events.removeWhere((e) => e.isFault);
    } else {
      _events.clear();
    }
    await _persistEvents();
    _emitToast(faultsOnly ? 'Fault log cleared' : 'Event log cleared');
    _safeNotify();
  }

  Future<void> addOrUpdateSavedController({
    required String deviceId,
    required String bleName,
    required String customName,
  }) async {
    final trimmed = customName.trim().isNotEmpty ? customName.trim() : bleName;
    final idx = _savedControllers.indexWhere((c) => c.deviceId == deviceId);
    if (idx >= 0) {
      _savedControllers[idx] =
          _savedControllers[idx].copyWith(customName: trimmed, bleName: bleName);
    } else {
      _savedControllers.insert(
        0,
        SavedController(
          deviceId: deviceId,
          bleName: bleName,
          customName: trimmed,
        ),
      );
    }
    if (_connectedDeviceId == deviceId || _lastDeviceId == deviceId) {
      _lastDeviceName = trimmed;
      _telemetry = _telemetry.copyWith(deviceName: trimmed);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastDeviceName, trimmed);
    }
    await _persistSavedControllers();
    _safeNotify();
  }

  Future<void> renameSavedController(String deviceId, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final idx = _savedControllers.indexWhere((c) => c.deviceId == deviceId);
    if (idx < 0) return;
    _savedControllers[idx] = _savedControllers[idx].copyWith(customName: trimmed);
    if (_connectedDeviceId == deviceId || _lastDeviceId == deviceId) {
      _lastDeviceName = trimmed;
      _telemetry = _telemetry.copyWith(deviceName: trimmed);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastDeviceName, trimmed);
    }
    await _persistSavedControllers();
    _emitToast('Controller renamed');
    _safeNotify();
  }

  Future<void> removeSavedController(String deviceId) async {
    final wasConnected = _connectedDeviceId == deviceId;
    if (wasConnected) {
      await disconnect(silent: true);
    }
    _savedControllers.removeWhere((c) => c.deviceId == deviceId);
    await _persistSavedControllers();
    await _deleteControllerPassword(deviceId);

    if (_lastDeviceId == deviceId || _savedControllers.isEmpty) {
      _cancelReconnect();
      final prefs = await SharedPreferences.getInstance();
      if (_savedControllers.isNotEmpty) {
        final fallback = _savedControllers.first;
        _lastDeviceId = fallback.deviceId;
        _lastDeviceName = fallback.customName;
        await prefs.setString(_prefLastDeviceId, fallback.deviceId);
        await prefs.setString(_prefLastDeviceName, fallback.customName);
      } else {
        _lastDeviceId = null;
        _lastDeviceName = _noControllerLabel;
        await prefs.remove(_prefLastDeviceId);
        await prefs.remove(_prefLastDeviceName);
      }
      if (!_telemetry.connected) {
        _telemetry = ControllerTelemetry.offline(deviceName: _lastDeviceName);
      }
    }

    _emitToast('Controller removed');
    _safeNotify();
  }

  Future<bool> connectToSavedController(SavedController unit) async {
    final permitted = await _ensureBlePermissions();
    if (!permitted) return false;
    final savedPassword = await _readControllerPassword(unit.deviceId);
    final dev = BluetoothDevice.fromId(unit.deviceId);
    final res = await connectToDevice(
      dev,
      customName: unit.customName,
      fallbackBleName: unit.bleName,
      pairPassword: savedPassword,
    );
    return res;
  }

  void _emitToast(String msg) {
    _toastMessage = msg;
    _toastNonce++;
    _safeNotify();
  }

  void _logEvent(String title, String detail, {bool isFault = false}) {
    _events.insert(
      0,
      ControllerEventLog(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        title: title,
        detail: detail,
        timestamp: DateTime.now(),
        isFault: isFault,
      ),
    );
    if (_events.length > _maxEventLogs) {
      _events.removeRange(_maxEventLogs, _events.length);
    }
    unawaited(_persistEvents());
  }

  Future<bool> hasBlePermissions() async {
    if (!Platform.isAndroid) return true;
    final scanGranted = await Permission.bluetoothScan.isGranted;
    final connGranted = await Permission.bluetoothConnect.isGranted;
    if (scanGranted && connGranted) return true;
    return await Permission.locationWhenInUse.isGranted;
  }

  Future<bool> requestBlePermissions() async {
    return _ensureBlePermissions();
  }

  Future<bool> isBluetoothOn() async {
    final state = await _waitForAdapterState();
    return state == BluetoothAdapterState.on;
  }

  Future<bool> _ensureBlePermissions() async {
    if (!Platform.isAndroid) return true;

    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
    ].request();

    final scanOk = statuses[Permission.bluetoothScan]?.isGranted ?? false;
    final connOk = statuses[Permission.bluetoothConnect]?.isGranted ?? false;

    if (!scanOk || !connOk) {
      // On Android 11 and below, location permission is used for BLE scanning.
      final locStatus = await Permission.locationWhenInUse.request();
      if (!locStatus.isGranted) {
        _emitToast('Nearby Devices permission required');
        return false;
      }
      return true;
    }

    return true;
  }

  Future<BluetoothAdapterState> _waitForAdapterState() async {
    try {
      return await FlutterBluePlus.adapterState
          .where((s) => s != BluetoothAdapterState.unknown)
          .first
          .timeout(
            const Duration(seconds: 3),
            onTimeout: () => BluetoothAdapterState.off,
          );
    } catch (_) {
      return BluetoothAdapterState.off;
    }
  }

  Future<void> startScan() async {
    if (_isScanning || _disposed) return;
    final permitted = await _ensureBlePermissions();
    if (!permitted) return;

    final state = await _waitForAdapterState();
    if (state != BluetoothAdapterState.on) {
      _emitToast('Turn on Bluetooth');
      return;
    }

    _scanResults.clear();
    _isScanning = true;
    _safeNotify();

    await _scanSub?.cancel();
    _scanSub = FlutterBluePlus.scanResults.listen((results) {
      final filtered = results.where((r) {
        final name = r.device.platformName.trim();
        final advName = r.advertisementData.advName.trim();
        return name.isNotEmpty || advName.isNotEmpty;
      }).toList();

      filtered.sort((a, b) {
        final aMatch = _isZynvoDevice(a) ? 0 : 1;
        final bMatch = _isZynvoDevice(b) ? 0 : 1;
        if (aMatch != bMatch) return aMatch.compareTo(bMatch);
        return b.rssi.compareTo(a.rssi);
      });

      _scanResults
        ..clear()
        ..addAll(filtered);
      _safeNotify();
    });

    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 8));
    } catch (_) {
      _emitToast('Scan failed');
    } finally {
      _isScanning = false;
      await _scanSub?.cancel();
      _scanSub = null;
      _safeNotify();
    }
  }

  bool _isZynvoDevice(ScanResult r) {
    final name =
        '${r.device.platformName} ${r.advertisementData.advName}'.toUpperCase();
    return name.contains('ZYNVO') ||
        name.contains('ZYVOLT') ||
        name.contains('DG') ||
        name.contains('AMF');
  }

  Future<void> stopScan() async {
    await _scanSub?.cancel();
    _scanSub = null;
    if (!_isScanning) return;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    _isScanning = false;
    _safeNotify();
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempts = 0;
  }

  void _scheduleAutoReconnect() {
    if (_disposed || _manualDisconnect || _pairRejected || _lastDeviceId == null) {
      return;
    }
    if (_reconnectTimer?.isActive ?? false) return;

    _reconnectTimer = Timer.periodic(const Duration(seconds: 8), (timer) async {
      if (_disposed || _manualDisconnect || _pairRejected || _telemetry.connected) {
        _cancelReconnect();
        return;
      }
      if (_isConnecting) return;
      if (_reconnectAttempts >= _maxReconnectAttempts) {
        _cancelReconnect();
        return;
      }

      final state = await _waitForAdapterState();
      if (state != BluetoothAdapterState.on) return;

      final idx =
          _savedControllers.indexWhere((c) => c.deviceId == _lastDeviceId);
      if (idx < 0) {
        _cancelReconnect();
        return;
      }

      _reconnectAttempts++;
      final unit = _savedControllers[idx];
      final savedPassword = await _readControllerPassword(unit.deviceId);
      await connectToDevice(
        BluetoothDevice.fromId(unit.deviceId),
        customName: unit.customName,
        fallbackBleName: unit.bleName,
        pairPassword: savedPassword,
        silentOnFailure: true,
        preserveReconnectState: true,
      );
    });
  }

  /// Scans nearby BLE devices for an exact case-sensitive name match,
  /// connects, verifies `PAIR:<password>`, and saves only upon `PAIR:OK`.
  Future<PairResult> pairAndConnectByExactCredentials({
    required String exactName,
    required String password,
  }) async {
    final targetName = exactName.trim();
    final targetPass = password.replaceAll(RegExp(r'[\r\n]'), '').trim();
    if (targetName.isEmpty || targetPass.isEmpty) {
      ZynvoHaptics.error();
      return const PairResult(
        PairStatus.invalidInput,
        'Enter exact controller name and password',
      );
    }

    final permitted = await _ensureBlePermissions();
    if (!permitted) {
      ZynvoHaptics.error();
      return const PairResult(
        PairStatus.permissionDenied,
        'Allow Nearby Devices permission first',
      );
    }

    final state = await _waitForAdapterState();
    if (state != BluetoothAdapterState.on) {
      ZynvoHaptics.error();
      return const PairResult(
        PairStatus.bluetoothOff,
        'Turn on Bluetooth to connect',
      );
    }

    await stopScan();
    _isScanning = true;
    _safeNotify();

    ScanResult? matched;
    final foundCompleter = Completer<ScanResult?>();

    try {
      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        for (final r in results) {
          if (exactNameMatches(
            targetName,
            platformName: r.device.platformName,
            advName: r.advertisementData.advName,
          )) {
            matched = r;
            if (!foundCompleter.isCompleted) {
              foundCompleter.complete(r);
            }
            break;
          }
        }
      });

      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 10));
      matched ??= await foundCompleter.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => null,
      );
    } catch (_) {
      ZynvoHaptics.error();
      return const PairResult(PairStatus.failed, 'Bluetooth scan failed');
    } finally {
      await stopScan();
    }

    if (matched == null) {
      ZynvoHaptics.error();
      return PairResult(
        PairStatus.notFound,
        'Controller "$targetName" not found nearby',
      );
    }

    final matchedPlatform = matched!.device.platformName.trim();
    final matchedAdv = matched!.advertisementData.advName.trim();
    final actualBleName =
        matchedPlatform == targetName ? matchedPlatform : matchedAdv;

    return _connectWithResult(
      matched!.device,
      customName: targetName,
      fallbackBleName: actualBleName.isNotEmpty ? actualBleName : targetName,
      pairPassword: targetPass,
      requirePairAck: true,
    );
  }

  /// Computes lowercase hex HMAC-SHA256(key: password, message: nonce).
  static String computePairHmac(String password, String nonce) {
    final key = utf8.encode(password);
    final msg = utf8.encode(nonce);
    return Hmac(sha256, key).convert(msg).toString().toLowerCase();
  }

  /// Constant-time string comparison to reduce timing side-channel risk.
  static bool constantTimeEquals(String a, String b) {
    final ba = utf8.encode(a);
    final bb = utf8.encode(b);
    if (ba.length != bb.length) return false;
    var diff = 0;
    for (int i = 0; i < ba.length; i++) {
      diff |= ba[i] ^ bb[i];
    }
    return diff == 0;
  }

  Future<PairResult> _verifyPairPasswordOnConnectedDevice(
    String password,
  ) async {
    final cleanPass = password.replaceAll(RegExp(r'[\r\n]'), '').trim();
    if (cleanPass.isEmpty) {
      return const PairResult(PairStatus.wrongPassword, 'Password is required');
    }
    if (_txChar == null) {
      return const PairResult(PairStatus.failed, 'Controller not ready');
    }

    // Step 1: Request fresh random nonce from controller (never send password plaintext).
    if (_chalCompleter != null && !_chalCompleter!.isCompleted) {
      _chalCompleter!.complete(null);
    }
    final chalCompleter = Completer<String?>();
    _chalCompleter = chalCompleter;

    try {
      final helloBytes = utf8.encode('PAIR:HELLO\n');
      final supportsWithoutResp = _txChar!.properties.writeWithoutResponse;
      await _txChar!.write(helloBytes, withoutResponse: supportsWithoutResp);
    } catch (_) {
      _chalCompleter = null;
      return const PairResult(PairStatus.failed, 'Failed to start pairing');
    }

    String? nonce;
    try {
      nonce = await chalCompleter.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => null,
      );
    } finally {
      _chalCompleter = null;
    }

    if (nonce == null || !RegExp(r'^[0-9a-fA-F]{16,64}$').hasMatch(nonce)) {
      return const PairResult(
        PairStatus.failed,
        'Controller requires updated secure firmware',
      );
    }

    // Step 2: Send HMAC-SHA256(password, nonce).
    final proof = computePairHmac(cleanPass, nonce.toLowerCase());
    _completePair(const PairResult(PairStatus.failed, 'Superseded'));
    final completer = Completer<PairResult>();
    _pairCompleter = completer;

    try {
      final bytes = utf8.encode('PAIR:RESP:$proof\n');
      final supportsWithoutResp = _txChar!.properties.writeWithoutResponse;
      await _txChar!.write(bytes, withoutResponse: supportsWithoutResp);
    } catch (_) {
      _pairCompleter = null;
      return const PairResult(PairStatus.failed, 'Failed to send proof');
    }

    try {
      return await completer.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => const PairResult(
          PairStatus.timeout,
          'Controller did not verify password',
        ),
      );
    } finally {
      _pairCompleter = null;
    }
  }

  Future<bool> connectToDevice(
    BluetoothDevice device, {
    String? customName,
    String? fallbackBleName,
    String? pairPassword,
    bool silentOnFailure = false,
    bool preserveReconnectState = false,
  }) async {
    final res = await _connectWithResult(
      device,
      customName: customName,
      fallbackBleName: fallbackBleName,
      pairPassword: pairPassword,
      requirePairAck: (pairPassword != null && pairPassword.trim().isNotEmpty),
      silentOnFailure: silentOnFailure,
      preserveReconnectState: preserveReconnectState,
    );
    return res.status == PairStatus.ok;
  }

  Future<PairResult> _connectWithResult(
    BluetoothDevice device, {
    String? customName,
    String? fallbackBleName,
    String? pairPassword,
    bool requirePairAck = false,
    bool silentOnFailure = false,
    bool preserveReconnectState = false,
  }) async {
    if (_isConnecting || _disposed) {
      return const PairResult(PairStatus.failed, 'Connection busy');
    }

    await stopScan();
    if (!preserveReconnectState) {
      _cancelReconnect();
      _pairRejected = false;
    }
    _manualDisconnect = false;
    await disconnect(
      silent: true,
      keepManualFlag: true,
      keepReconnectTimer: preserveReconnectState,
    );

    _isConnecting = true;
    _paired = false;
    _rxBuffer = '';
    _safeNotify();

    try {
      await device.connect(
        autoConnect: false,
        timeout: const Duration(seconds: 12),
      );
      if (_disposed) {
        try {
          await device.disconnect();
        } catch (_) {}
        return const PairResult(PairStatus.failed, 'Disposed');
      }
      _device = device;

      try {
        if (Platform.isAndroid) {
          await device.requestMtu(247);
        }
      } catch (_) {}

      final services = await device.discoverServices();
      BluetoothCharacteristic? foundTx;
      BluetoothCharacteristic? foundRx;

      for (final svc in services) {
        if (svc.uuid.toString().toLowerCase() == serviceUuid) {
          for (final ch in svc.characteristics) {
            final u = ch.uuid.toString().toLowerCase();
            if (u == txCharUuid) foundTx = ch;
            if (u == rxCharUuid) foundRx = ch;
          }
        }
      }

      if (foundTx == null || foundRx == null) {
        await device.disconnect();
        _device = null;
        _isConnecting = false;
        if (!silentOnFailure) {
          ZynvoHaptics.error();
          _emitToast('Incompatible BLE controller');
        }
        _safeNotify();
        return const PairResult(
          PairStatus.incompatible,
          'Incompatible BLE controller',
        );
      }

      _txChar = foundTx;
      _rxChar = foundRx;

      await _rxChar!.setNotifyValue(true);
      await _rxSub?.cancel();
      _rxSub = _rxChar!.onValueReceived.listen(_onBleBytes);

      await _connSub?.cancel();
      _connSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _handleUnexpectedDisconnect();
        }
      });

      // Verify PAIR:<password> before marking connected or saving credentials.
      if (requirePairAck) {
        final pairRes =
            await _verifyPairPasswordOnConnectedDevice(pairPassword ?? '');
        if (pairRes.status != PairStatus.ok) {
          final rejected = pairRes.status == PairStatus.wrongPassword ||
              pairRes.status == PairStatus.locked;
          if (rejected) {
            _pairRejected = true;
            _cancelReconnect();
          }
          try {
            await device.disconnect();
          } catch (_) {}
          _device = null;
          _txChar = null;
          _rxChar = null;
          _paired = false;
          _isConnecting = false;
          await _connSub?.cancel();
          _connSub = null;
          await _rxSub?.cancel();
          _rxSub = null;
          if (!silentOnFailure || rejected) {
            ZynvoHaptics.error();
            _emitToast(pairRes.message);
          }
          _safeNotify();
          return pairRes;
        }
        _paired = true;
        _pairRejected = false;
        await Future.delayed(const Duration(milliseconds: 120));
      } else {
        _paired = true;
      }

      final id = device.remoteId.str;
      if (_lastFaultDeviceId != id) {
        _lastFaultCode = 0;
        _lastFaultDeviceId = id;
      }
      _usesLegacy9AutoFormat = false;
      _usesLegacy8ManFormat = false;

      final platformName = device.platformName.trim();
      final bleName = platformName.isNotEmpty
          ? platformName
          : ((fallbackBleName != null && fallbackBleName.trim().isNotEmpty)
              ? fallbackBleName.trim()
              : (customName?.trim() ?? 'Controller'));

      final existingIdx = _savedControllers.indexWhere((c) => c.deviceId == id);
      final displayName = (customName != null && customName.trim().isNotEmpty)
          ? customName.trim()
          : (existingIdx >= 0
              ? _savedControllers[existingIdx].customName
              : bleName);

      await addOrUpdateSavedController(
        deviceId: id,
        bleName: bleName,
        customName: displayName,
      );
      if (pairPassword != null && pairPassword.trim().isNotEmpty) {
        await _saveControllerPassword(id, pairPassword.trim());
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastDeviceId, id);
      await prefs.setString(_prefLastDeviceName, displayName);
      _connectedDeviceId = id;
      _lastDeviceId = id;
      _lastDeviceName = displayName;
      _cancelReconnect();

      _telemetry = _telemetry.copyWith(
        connected: true,
        deviceName: displayName,
        engineState: EngineState.standby,
        rssi: -58,
      );
      _isConnecting = false;
      _logEvent('BLE Paired', 'Connected to $displayName');
      _emitToast('Connected to $displayName');
      ZynvoHaptics.heavy();
      _safeNotify();

      _startRssiPolling();
      await sendCommand('SYS:STATUS');
      await Future.delayed(const Duration(milliseconds: 180));
      if (_telemetry.connected && !_disposed) {
        await sendCommand('SET:GET');
      }
      return const PairResult(PairStatus.ok, 'Connected');
    } catch (_) {
      _device = null;
      _txChar = null;
      _rxChar = null;
      _paired = false;
      _isConnecting = false;
      if (!silentOnFailure) {
        ZynvoHaptics.error();
        _emitToast('Connection failed');
      }
      _safeNotify();
      return const PairResult(PairStatus.failed, 'Connection failed');
    }
  }

  void _startRssiPolling() {
    _rssiTimer?.cancel();
    _connectedAt = DateTime.now();
    _lastTelemetryAt = null;
    _isTelemetryStale = false;
    _startTelemetryWatchdog();
    _rssiTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_device == null || !_telemetry.connected || _disposed) return;
      try {
        final rssi = await _device!.readRssi();
        _telemetry = _telemetry.copyWith(rssi: rssi);
        _safeNotify();
      } catch (_) {}
    });
  }

  void _startTelemetryWatchdog() {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || !_telemetry.connected) {
        _stopTelemetryWatchdog();
        return;
      }
      final ref = _lastTelemetryAt ?? _connectedAt;
      if (ref == null) return;
      final age = DateTime.now().difference(ref).inSeconds;
      final staleNow = age >= _staleTelemetryThresholdSeconds;
      if (staleNow != _isTelemetryStale) {
        _isTelemetryStale = staleNow;
        if (staleNow) {
          ZynvoHaptics.error();
          _logEvent('Telemetry Stale', 'No live data for ${age}s');
        }
        _safeNotify();
      }
    });
  }

  void _stopTelemetryWatchdog() {
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _lastTelemetryAt = null;
    _connectedAt = null;
    _isTelemetryStale = false;
  }

  void _failPendingCompleters() {
    if (_chalCompleter != null && !_chalCompleter!.isCompleted) {
      _chalCompleter!.complete(null);
    }
    _completePair(
      const PairResult(PairStatus.failed, 'Controller disconnected'),
    );
    _completeAuth(
      const PinAuthResult(PinAuthStatus.notConnected, 'Controller disconnected'),
    );
    if (_pinChangeCompleter != null && !_pinChangeCompleter!.isCompleted) {
      _pinChangeCompleter!.complete(false);
    }
    if (_settingsSaveCompleter != null &&
        !_settingsSaveCompleter!.isCompleted) {
      _settingsSaveCompleter!.complete(_SaveAckStatus.error);
    }
  }

  void _handleUnexpectedDisconnect() {
    _rssiTimer?.cancel();
    _stopTelemetryWatchdog();
    _rxSub?.cancel();
    _rxSub = null;
    _txChar = null;
    _rxChar = null;
    _device = null;
    _connectedDeviceId = null;
    _paired = false;
    _rxBuffer = '';
    _failPendingCompleters();
    lockSettings(silent: true);

    if (_telemetry.connected) {
      _logEvent('BLE Disconnected', _telemetry.deviceName);
      _emitToast('Controller disconnected');
    }
    _telemetry = ControllerTelemetry.offline(deviceName: _lastDeviceName);
    _safeNotify();

    if (!_manualDisconnect && !_pairRejected) {
      _scheduleAutoReconnect();
    }
  }

  Future<void> disconnect({
    bool silent = false,
    bool keepManualFlag = false,
    bool keepReconnectTimer = false,
  }) async {
    if (!keepManualFlag) {
      _manualDisconnect = true;
    }
    if (!keepReconnectTimer) {
      _cancelReconnect();
    }

    _rssiTimer?.cancel();
    _stopTelemetryWatchdog();
    await _connSub?.cancel();
    _connSub = null;
    await _rxSub?.cancel();
    _rxSub = null;
    _rxBuffer = '';
    _paired = false;
    _failPendingCompleters();
    lockSettings(silent: true);

    if (_device != null) {
      try {
        await _device!.disconnect();
      } catch (_) {}
    }
    _device = null;
    _txChar = null;
    _rxChar = null;
    _connectedDeviceId = null;

    if (!keepManualFlag) {
      _lastFaultCode = 0;
    }

    _telemetry = ControllerTelemetry.offline(deviceName: _lastDeviceName);
    if (!silent) {
      _logEvent('BLE Disconnected', 'Disconnected manually');
      _emitToast('Disconnected');
    }
    _safeNotify();
  }

  Future<bool> sendCommand(String cmd) async {
    final clean = cmd.replaceAll(RegExp(r'[\r\n]'), '').trim();
    if (clean.isEmpty) return false;
    if (_txChar == null || !_telemetry.connected) {
      _emitToast('Controller offline');
      return false;
    }
    try {
      final bytes = utf8.encode('$clean\n');
      final supportsWithoutResp = _txChar!.properties.writeWithoutResponse;
      await _txChar!.write(bytes, withoutResponse: supportsWithoutResp);
      return true;
    } catch (_) {
      _emitToast('Command failed');
      return false;
    }
  }

  // ===================== OPERATIONAL COMMANDS ============================

  Future<void> setMode(ControlMode mode) async {
    final cmd = switch (mode) {
      ControlMode.auto => 'MODE:AUTO',
      ControlMode.manual => 'MODE:MANUAL',
      ControlMode.off => 'MODE:OFF',
    };
    if (await sendCommand(cmd)) {
      _logEvent('Mode Changed', mode.name.toUpperCase());
    }
  }

  Future<void> startDg() async {
    if (await sendCommand('DG:START')) {
      _logEvent('Manual Start', 'Start command sent');
    }
  }

  Future<void> stopDg() async {
    if (await sendCommand('DG:STOP')) {
      _logEvent('Manual Stop', 'Stop command sent');
    }
  }

  Future<void> toggleMainsContactor(bool on) async {
    await sendCommand(on ? 'CONT:MAINS_ON' : 'CONT:MAINS_OFF');
  }

  Future<void> toggleDgContactor(bool on) async {
    await sendCommand(on ? 'CONT:DG_ON' : 'CONT:DG_OFF');
  }

  Future<void> clearFaults() async {
    if (await sendCommand('FAULT:CLEAR')) {
      _logEvent('Fault Reset', 'Clear command sent');
      _emitToast('Fault reset sent');
    }
  }

  Future<void> resetServiceCounter() async {
    final pin = _sessionVerifiedPin;
    if (!_settingsUnlocked || pin == null) {
      ZynvoHaptics.error();
      _emitToast('Unlock Settings with PIN first');
      return;
    }
    if (await sendCommand('SRV:RESET:$pin')) {
      _telemetry = _telemetry.copyWith(serviceUsedMinutes: 0);
      _logEvent('Service Reset', 'Controller service timer cleared');
      _emitToast('Service counter reset');
      _safeNotify();
    }
  }

  Future<void> resetRuntimeCounter() async {
    final pin = _sessionVerifiedPin;
    if (!_settingsUnlocked || pin == null) {
      ZynvoHaptics.error();
      _emitToast('Unlock Settings with PIN first');
      return;
    }
    if (await sendCommand('RUN:RESET:$pin')) {
      _telemetry = _telemetry.copyWith(runMinutes: 0);
      _logEvent('Runtime Reset', 'Controller runtime log cleared');
      _emitToast('Runtime log reset');
      _safeNotify();
    }
  }

  // ===================== CONTROLLER-VERIFIED PIN AUTH ====================

  Future<PinAuthResult> unlockSettingsWithControllerPin(String pin) async {
    if (!_telemetry.connected || _txChar == null) {
      return const PinAuthResult(
        PinAuthStatus.notConnected,
        'Connect controller to unlock',
      );
    }
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      return const PinAuthResult(PinAuthStatus.badPin, 'Enter 4-digit PIN');
    }

    _completeAuth(
      const PinAuthResult(PinAuthStatus.timeout, 'Verification cancelled'),
    );
    _authCompleter = Completer<PinAuthResult>();
    final sent = await sendCommand('AUTH:$pin');
    if (!sent) {
      _authCompleter = null;
      return const PinAuthResult(
        PinAuthStatus.notConnected,
        'Failed to contact controller',
      );
    }

    try {
      final result = await _authCompleter!.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => const PinAuthResult(
          PinAuthStatus.timeout,
          'Controller did not respond',
        ),
      );
      if (result.status == PinAuthStatus.ok) {
        _settingsUnlocked = true;
        _sessionVerifiedPin = pin;
        _captureSettingsSnapshot();
        _startSettingsAutoLock();
        _safeNotify();
        await sendCommand('SET:GET');
      }
      return result;
    } finally {
      _authCompleter = null;
    }
  }

  void _startSettingsAutoLock() {
    _settingsAutoLockTimer?.cancel();
    _settingsAutoLockSeconds = _settingsAutoLockTotalSeconds;
    _settingsAutoLockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || !_settingsUnlocked) {
        _stopSettingsAutoLock();
        return;
      }
      if (_settingsAutoLockSeconds <= 1) {
        _stopSettingsAutoLock();
        discardSettingsChanges(notify: false);
        lockSettings(silent: true);
        _emitToast('Settings auto-locked (idle)');
        return;
      }
      _settingsAutoLockSeconds--;
      _safeNotify();
    });
  }

  void _stopSettingsAutoLock() {
    _settingsAutoLockTimer?.cancel();
    _settingsAutoLockTimer = null;
    _settingsAutoLockSeconds = _settingsAutoLockTotalSeconds;
  }

  void touchSettingsActivity() {
    if (!_settingsUnlocked) return;
    _settingsAutoLockSeconds = _settingsAutoLockTotalSeconds;
  }

  void _captureSettingsSnapshot() {
    _savedAutoSnapshot = List<ControllerParam>.from(_autoTimers);
    _savedManualSnapshot = List<ControllerParam>.from(_manualTimers);
    _savedLimitSnapshot = List<ControllerParam>.from(_limitParams);
    _savedOpenWireSnapshot = _openWireProtection;
    _savedBuzzerSnapshot = _faultBuzzerAlarm;
    _savedAutoRunDetectSnapshot = _autoRunDetectDelay;
    _savedManualRunDetectSnapshot = _manualRunDetectDelay;
    _hasUnsavedSettingsChanges = false;
  }

  void discardSettingsChanges({bool notify = true}) {
    if (_savedAutoSnapshot != null) {
      _autoTimers = List<ControllerParam>.from(_savedAutoSnapshot!);
    }
    if (_savedManualSnapshot != null) {
      _manualTimers = List<ControllerParam>.from(_savedManualSnapshot!);
    }
    if (_savedLimitSnapshot != null) {
      _limitParams = List<ControllerParam>.from(_savedLimitSnapshot!);
      _telemetry =
          _telemetry.copyWith(serviceIntervalHours: _limitParams[5].value);
    }
    if (_savedOpenWireSnapshot != null) {
      _openWireProtection = _savedOpenWireSnapshot!;
    }
    if (_savedBuzzerSnapshot != null) {
      _faultBuzzerAlarm = _savedBuzzerSnapshot!;
    }
    _autoRunDetectDelay = _savedAutoRunDetectSnapshot;
    _manualRunDetectDelay = _savedManualRunDetectSnapshot;
    _hasUnsavedSettingsChanges = false;
    if (notify) {
      _safeNotify();
    }
  }

  void lockSettings({bool silent = false}) {
    _stopSettingsAutoLock();
    final wasUnlocked = _settingsUnlocked;
    _settingsUnlocked = false;
    _sessionVerifiedPin = null;
    _hasUnsavedSettingsChanges = false;
    if (wasUnlocked) {
      if (!silent) _emitToast('Settings locked');
      _safeNotify();
    }
  }

  Future<bool> changeControllerPin(String newPin) async {
    if (_isUpdatingPin) return false;
    if (!_settingsUnlocked || _sessionVerifiedPin == null) return false;
    if (!RegExp(r'^\d{4}$').hasMatch(newPin)) {
      _emitToast('PIN must be 4 digits');
      return false;
    }

    touchSettingsActivity();
    _isUpdatingPin = true;
    _pinChangeCompleter = Completer<bool>();
    _safeNotify();

    try {
      final sent = await sendCommand('PIN:SET:$_sessionVerifiedPin:$newPin');
      if (!sent) return false;

      final ok = await _pinChangeCompleter!.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => false,
      );
      if (ok) {
        _sessionVerifiedPin = newPin;
        _logEvent('PIN Updated', 'Controller password updated');
        _emitToast('Controller PIN updated');
      } else {
        _emitToast('PIN update rejected');
      }
      return ok;
    } finally {
      _pinChangeCompleter = null;
      _isUpdatingPin = false;
      _safeNotify();
    }
  }

  Future<bool> resetControllerPinToDefault() async {
    if (_isUpdatingPin) return false;
    if (!_settingsUnlocked || _sessionVerifiedPin == null) return false;

    touchSettingsActivity();
    _isUpdatingPin = true;
    _pinChangeCompleter = Completer<bool>();
    _safeNotify();

    try {
      final sent = await sendCommand('PIN:RESET:$_sessionVerifiedPin');
      if (!sent) return false;

      final ok = await _pinChangeCompleter!.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => false,
      );
      if (ok) {
        _sessionVerifiedPin = '9800';
        _logEvent('PIN Reset', 'Controller password reset to 9800');
        _emitToast('PIN reset to 9800');
      } else {
        _emitToast('PIN reset failed');
      }
      return ok;
    } finally {
      _pinChangeCompleter = null;
      _isUpdatingPin = false;
      _safeNotify();
    }
  }

  // ===================== SETTINGS EDIT & CONTROLLER SYNC =================

  static String? validateLimitParams(List<ControllerParam> limits) {
    int? findVal(String id) {
      for (final p in limits) {
        if (p.id == id) return p.value;
      }
      return null;
    }

    final mainsUv = findVal('mains_uv');
    final mainsOv = findVal('mains_ov');
    if (mainsUv != null && mainsOv != null && mainsUv >= mainsOv) {
      return 'Mains UV (${mainsUv}V) must be below OV (${mainsOv}V)';
    }

    final dgUv = findVal('dg_uv');
    final dgOv = findVal('dg_ov');
    if (dgUv != null && dgOv != null && dgUv >= dgOv) {
      return 'DG UV (${dgUv}V) must be below OV (${dgOv}V)';
    }

    return null;
  }

  String? get settingsValidationError => validateLimitParams(_limitParams);

  bool get hasHighCrankDurationWarning {
    final autoCrank = _autoTimers
        .firstWhere(
          (p) => p.id == 'crank_on',
          orElse: () => _autoTimers.first,
        )
        .value;
    final manCrank = _manualTimers
        .firstWhere(
          (p) => p.id == 'man_crank_on',
          orElse: () => _manualTimers.first,
        )
        .value;
    return autoCrank > 15 || manCrank > 15;
  }

  void updateAutoParam(String id, int value) {
    touchSettingsActivity();
    _autoTimers = _autoTimers
        .map((p) => p.id == id ? p.copyWith(value: value.clamp(p.min, p.max)) : p)
        .toList();
    _hasUnsavedSettingsChanges = true;
    _safeNotify();
  }

  void updateManualParam(String id, int value) {
    touchSettingsActivity();
    _manualTimers = _manualTimers
        .map((p) => p.id == id ? p.copyWith(value: value.clamp(p.min, p.max)) : p)
        .toList();
    _hasUnsavedSettingsChanges = true;
    _safeNotify();
  }

  void updateLimitParam(String id, int value) {
    touchSettingsActivity();
    _limitParams = _limitParams
        .map((p) => p.id == id ? p.copyWith(value: value.clamp(p.min, p.max)) : p)
        .toList();
    if (id == 'service_int') {
      _telemetry = _telemetry.copyWith(serviceIntervalHours: value);
    }
    _hasUnsavedSettingsChanges = true;
    _safeNotify();
  }

  void setOpenWireProtection(bool enabled) {
    touchSettingsActivity();
    _openWireProtection = enabled;
    _hasUnsavedSettingsChanges = true;
    _safeNotify();
  }

  void setFaultBuzzerAlarm(bool enabled) {
    touchSettingsActivity();
    _faultBuzzerAlarm = enabled;
    _hasUnsavedSettingsChanges = true;
    _safeNotify();
  }

  void restoreDefaultSettings() {
    touchSettingsActivity();
    _autoTimers = ZynvoDefaults.autoTimers();
    _manualTimers = ZynvoDefaults.manualTimers();
    _limitParams = ZynvoDefaults.limitParams();
    _autoRunDetectDelay = 3;
    _manualRunDetectDelay = 3;
    _openWireProtection = true;
    _faultBuzzerAlarm = true;
    _hasUnsavedSettingsChanges = true;
    _emitToast('Defaults restored (tap Save to apply)');
    _safeNotify();
  }

  Future<_SaveAckStatus> _sendSettingsCommandAndWait(String command) async {
    _settingsSaveCompleter = Completer<_SaveAckStatus>();
    final sent = await sendCommand(command);
    if (!sent) {
      _settingsSaveCompleter = null;
      return _SaveAckStatus.error;
    }
    try {
      return await _settingsSaveCompleter!.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => _SaveAckStatus.timeout,
      );
    } finally {
      _settingsSaveCompleter = null;
    }
  }

  List<int> _buildAutoPayloadValues() {
    final base = _autoTimers.map((e) => e.value).toList();
    if (_usesLegacy9AutoFormat && base.length == 8) {
      return [
        base[0],
        base[1],
        base[2],
        base[3],
        _autoRunDetectDelay,
        base[4],
        base[5],
        base[6],
        base[7],
      ];
    }
    return base;
  }

  List<int> _buildManualPayloadValues() {
    final base = _manualTimers.map((e) => e.value).toList();
    if (_usesLegacy8ManFormat && base.length == 7) {
      return [
        base[0],
        base[1],
        base[2],
        base[3],
        _manualRunDetectDelay,
        base[4],
        base[5],
        base[6],
      ];
    }
    return base;
  }

  Future<bool> saveSettingsToController() async {
    if (_isSavingSettings) return false;
    if (!_settingsUnlocked || _sessionVerifiedPin == null) {
      _emitToast('Unlock settings first');
      return false;
    }
    if (!_telemetry.connected) {
      _emitToast('Controller offline');
      return false;
    }

    final validationError = settingsValidationError;
    if (validationError != null) {
      ZynvoHaptics.error();
      _emitToast(validationError);
      return false;
    }

    touchSettingsActivity();
    _isSavingSettings = true;
    _safeNotify();

    try {
      final pin = _sessionVerifiedPin!;
      final autoCsv = _buildAutoPayloadValues().join(',');
      final manCsv = _buildManualPayloadValues().join(',');
      final limCsv = _limitParams.map((e) => e.value).join(',');
      final ow = _openWireProtection ? 1 : 0;
      final bz = _faultBuzzerAlarm ? 1 : 0;

      final autoRes = await _sendSettingsCommandAndWait('SET:AUTO:$pin:$autoCsv');
      if (autoRes != _SaveAckStatus.saved) {
        _emitToast(_saveStatusMessage('Auto', autoRes));
        return false;
      }

      await Future.delayed(const Duration(milliseconds: 120));
      final manRes = await _sendSettingsCommandAndWait('SET:MAN:$pin:$manCsv');
      if (manRes != _SaveAckStatus.saved) {
        _emitToast(_saveStatusMessage('Manual', manRes));
        return false;
      }

      await Future.delayed(const Duration(milliseconds: 120));
      final limRes =
          await _sendSettingsCommandAndWait('SET:LIM:$pin:$limCsv,$ow,$bz');
      if (limRes == _SaveAckStatus.error ||
          limRes == _SaveAckStatus.authFailed) {
        _emitToast(_saveStatusMessage('Limits', limRes));
        return false;
      }
      if (limRes == _SaveAckStatus.timeout) {
        _emitToast('No confirmation from controller for limits');
        return false;
      }

      _captureSettingsSnapshot();
      _logEvent('Settings Saved', 'Synced to controller NVS');
      _emitToast('Settings saved to controller');
      return true;
    } finally {
      _isSavingSettings = false;
      _safeNotify();
    }
  }

  String _saveStatusMessage(String section, _SaveAckStatus status) {
    return switch (status) {
      _SaveAckStatus.authFailed => 'PIN rejected while saving $section',
      _SaveAckStatus.timeout => 'Controller timed out saving $section',
      _SaveAckStatus.error => 'Controller rejected $section settings',
      _SaveAckStatus.saved => 'Saved',
    };
  }

  // ===================== BLE RX PARSER ===================================

  static bool _isControlToken(String line) {
    return line == 'AUTH:OK' ||
        line == 'AUTH:BAD' ||
        line == 'AUTH:LOCKED' ||
        line == 'AUTH:NOPIN' ||
        line.startsWith('AUTH:FAIL') ||
        line.startsWith('CHAL:') ||
        line == 'PAIR:OK' ||
        line.startsWith('PAIR:FAIL') ||
        line == 'PAIR:LOCKED' ||
        line == 'ERR:UNPAIRED' ||
        line == 'PIN:SAVED' ||
        line == 'PIN:RESET_OK' ||
        line == 'PIN:ERR' ||
        line == 'SET:SAVED' ||
        line == 'SET:ERR' ||
        line.startsWith('SETDATA:');
  }

  void _onBleBytes(List<int> bytes) {
    final chunk = utf8.decode(bytes, allowMalformed: true);
    final single = chunk.trim();

    if (!chunk.contains('\n') &&
        ((single.startsWith('{') && single.endsWith('}')) ||
            _isControlToken(single))) {
      _handleBleLine(single);
      return;
    }

    _rxBuffer += chunk;
    if (_rxBuffer.length > _maxRxBufferChars) {
      _rxBuffer = _rxBuffer.substring(_rxBuffer.length - _maxRxBufferChars);
    }

    final parts = _rxBuffer.split(RegExp(r'\r?\n'));
    _rxBuffer = parts.removeLast();
    for (final rawLine in parts) {
      final line = rawLine.trim();
      if (line.isNotEmpty) {
        _handleBleLine(line);
      }
    }
  }

  @visibleForTesting
  void setPairedForTesting(bool paired) {
    _paired = paired;
  }

  @visibleForTesting
  void handleBleLineForTesting(String line) => _handleBleLine(line.trim());

  void _handleBleLine(String line) {
    if (line.startsWith('CHAL:')) {
      final nonce = line.substring(5).trim();
      if (_chalCompleter != null && !_chalCompleter!.isCompleted) {
        _chalCompleter!.complete(nonce);
      }
      return;
    }

    if (line == 'PAIR:OK') {
      _paired = true;
      _pairRejected = false;
      _completePair(const PairResult(PairStatus.ok, 'Paired'));
      return;
    }
    if (line == 'PAIR:LOCKED') {
      _paired = false;
      _pairRejected = true;
      _completePair(
        const PairResult(
          PairStatus.locked,
          'Pairing locked on controller',
        ),
      );
      return;
    }
    if (line.startsWith('PAIR:FAIL')) {
      _paired = false;
      _pairRejected = true;
      final msg = line.startsWith('PAIR:FAIL:')
          ? 'Wrong password (${line.substring(10)} left)'
          : 'Wrong controller password';
      _completePair(PairResult(PairStatus.wrongPassword, msg));
      return;
    }

    // Defense-in-depth: ignore telemetry, settings, and auth tokens until paired.
    if (!_paired) {
      if (line == 'ERR:UNPAIRED') {
        _completePair(
          const PairResult(
            PairStatus.wrongPassword,
            'Controller password required',
          ),
        );
      }
      return;
    }

    if (line.startsWith('{') && line.endsWith('}')) {
      _parseTelemetryJson(line);
      return;
    }

    if (line == 'AUTH:OK') {
      _completeAuth(const PinAuthResult(PinAuthStatus.ok, 'Unlocked'));
      return;
    }
    if (line == 'AUTH:BAD' || line.startsWith('AUTH:FAIL')) {
      final detail = line.startsWith('AUTH:FAIL:')
          ? 'Incorrect PIN (${line.substring(10)} left)'
          : 'Incorrect PIN';
      _completeAuth(PinAuthResult(PinAuthStatus.badPin, detail));
      _completeSave(_SaveAckStatus.authFailed);
      return;
    }
    if (line == 'AUTH:LOCKED') {
      _completeAuth(
        const PinAuthResult(PinAuthStatus.locked, 'Locked for 60s'),
      );
      _completeSave(_SaveAckStatus.authFailed);
      return;
    }
    if (line == 'AUTH:NOPIN') {
      _completeAuth(
        const PinAuthResult(PinAuthStatus.noPinSet, 'PIN not set on unit'),
      );
      _completeSave(_SaveAckStatus.authFailed);
      return;
    }
    if (line == 'ERR:UNPAIRED') {
      _paired = false;
      _completePair(
        const PairResult(PairStatus.wrongPassword, 'Controller password required'),
      );
      _completeAuth(
        const PinAuthResult(
          PinAuthStatus.notConnected,
          'Controller pairing required',
        ),
      );
      _completeSave(_SaveAckStatus.authFailed);
      return;
    }
    if (line == 'PIN:SAVED' || line == 'PIN:RESET_OK') {
      if (_pinChangeCompleter != null && !_pinChangeCompleter!.isCompleted) {
        _pinChangeCompleter!.complete(true);
      }
      return;
    }
    if (line == 'PIN:ERR') {
      if (_pinChangeCompleter != null && !_pinChangeCompleter!.isCompleted) {
        _pinChangeCompleter!.complete(false);
      }
      return;
    }
    if (line == 'SET:SAVED') {
      _completeSave(_SaveAckStatus.saved);
      return;
    }
    if (line == 'SET:ERR') {
      _completeSave(_SaveAckStatus.error);
      return;
    }
    if (line.startsWith('SETDATA:')) {
      _parseSettingsPacket(line.substring(8));
    }
  }

  void _completePair(PairResult result) {
    if (_pairCompleter != null && !_pairCompleter!.isCompleted) {
      _pairCompleter!.complete(result);
    }
  }

  void _completeAuth(PinAuthResult result) {
    if (_authCompleter != null && !_authCompleter!.isCompleted) {
      _authCompleter!.complete(result);
    }
  }

  void _completeSave(_SaveAckStatus status) {
    if (_settingsSaveCompleter != null &&
        !_settingsSaveCompleter!.isCompleted) {
      _settingsSaveCompleter!.complete(status);
    }
  }

  static ControllerTelemetry? parseTelemetryJsonLine(
    String raw,
    ControllerTelemetry current,
  ) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;

      final modeStr = (decoded['m'] ?? 'AUTO').toString().toUpperCase();
      final engStr = (decoded['e'] ?? 'OFF').toString().toUpperCase();
      final loadStr = (decoded['l'] ?? 'NONE').toString().toUpperCase();

      final mode = switch (modeStr) {
        'MANUAL' || 'MAN' => ControlMode.manual,
        'OFF' => ControlMode.off,
        _ => ControlMode.auto,
      };

      final engState = switch (engStr) {
        'CRANK' || 'CRANKING' || 'START' || 'PREHEAT' => EngineState.cranking,
        'RUN' || 'RUNNING' || 'WARMUP' || 'LOAD' => EngineState.running,
        'COOL' || 'COOLDOWN' || 'STOP' => EngineState.cooldown,
        'FAULT' => EngineState.fault,
        _ => EngineState.standby,
      };

      final loadSource = switch (loadStr) {
        'MAINS' => LoadSource.mains,
        'DG' => LoadSource.dg,
        _ => LoadSource.none,
      };

      final mv = _asIntStatic(decoded['mv']);
      final gv = _asIntStatic(decoded['gv']);
      final mp = _asIntStatic(decoded['mp']) != 0;
      final dp = _asIntStatic(decoded['dp']) != 0;
      final faultCode = _asIntStatic(decoded['f']);
      final faultText = (decoded['s'] ?? '').toString().trim();

      final runMin = decoded.containsKey('rm')
          ? _asIntStatic(decoded['rm'])
          : (decoded.containsKey('runMin')
              ? _asIntStatic(decoded['runMin'])
              : current.runMinutes);

      final srvMin = decoded.containsKey('sm')
          ? _asIntStatic(decoded['sm'])
          : (decoded.containsKey('srvMin')
              ? _asIntStatic(decoded['srvMin'])
              : current.serviceUsedMinutes);

      final srvInt = decoded.containsKey('si')
          ? _asIntStatic(decoded['si'])
          : current.serviceIntervalHours;

      final freq = decoded.containsKey('hz')
          ? _asDoubleStatic(decoded['hz'])
          : (decoded.containsKey('freq')
              ? _asDoubleStatic(decoded['freq'])
              : current.frequencyHz);

      final batt = decoded.containsKey('bv')
          ? _asDoubleStatic(decoded['bv'])
          : (decoded.containsKey('batt')
              ? _asDoubleStatic(decoded['batt'])
              : current.batteryVoltage);

      return current.copyWith(
        connected: true,
        mode: mode,
        engineState: faultCode != 0 ? EngineState.fault : engState,
        loadSource: loadSource,
        mainsVoltage: mv,
        dgVoltage: gv,
        mainsPresent: mp,
        dgPresent: dp,
        faultCode: faultCode,
        faultName: faultCode != 0
            ? (faultText.isNotEmpty ? faultText : 'Fault #$faultCode')
            : null,
        clearFaultName: faultCode == 0,
        runMinutes: runMin,
        serviceUsedMinutes: srvMin,
        serviceIntervalHours: srvInt > 0 ? srvInt : current.serviceIntervalHours,
        frequencyHz: freq,
        batteryVoltage: batt,
      );
    } catch (_) {
      return null;
    }
  }

  void _parseTelemetryJson(String raw) {
    final next = parseTelemetryJsonLine(raw, _telemetry);
    if (next == null) return;

    _lastTelemetryAt = DateTime.now();
    _isTelemetryStale = false;

    if (next.faultCode != 0 && next.faultCode != _lastFaultCode) {
      _lastFaultAt = DateTime.now();
      ZynvoHaptics.error();
      _logEvent(
        next.faultName ?? 'Fault #${next.faultCode}',
        'Mains ${next.mainsVoltage}V · DG ${next.dgVoltage}V',
        isFault: true,
      );
    } else if (next.faultCode == 0) {
      _lastFaultAt = null;
    }
    _lastFaultCode = next.faultCode;
    _telemetry = next;
    _safeNotify();
  }

  void _parseSettingsPacket(String payload) {
    final segments = payload.split(';');
    for (final rawSeg in segments) {
      final seg = rawSeg.trim();
      if (seg.startsWith('A=')) {
        final vals = _parseIntCsv(seg.substring(2));
        if (vals.length >= 8) {
          if (vals.length == 9) {
            _usesLegacy9AutoFormat = true;
            _autoRunDetectDelay = vals[4];
          } else {
            _usesLegacy9AutoFormat = false;
          }
          final mapped = vals.length == 9
              ? [vals[0], vals[1], vals[2], vals[3], vals[5], vals[6], vals[7], vals[8]]
              : vals.sublist(0, 8);
          _autoTimers = [
            for (int i = 0; i < _autoTimers.length; i++)
              _autoTimers[i].copyWith(
                value: mapped[i].clamp(_autoTimers[i].min, _autoTimers[i].max),
              ),
          ];
        }
      } else if (seg.startsWith('M=')) {
        final vals = _parseIntCsv(seg.substring(2));
        if (vals.length >= 7) {
          if (vals.length == 8) {
            _usesLegacy8ManFormat = true;
            _manualRunDetectDelay = vals[4];
          } else {
            _usesLegacy8ManFormat = false;
          }
          final mapped = vals.length == 8
              ? [vals[0], vals[1], vals[2], vals[3], vals[5], vals[6], vals[7]]
              : vals.sublist(0, 7);
          _manualTimers = [
            for (int i = 0; i < _manualTimers.length; i++)
              _manualTimers[i].copyWith(
                value: mapped[i].clamp(_manualTimers[i].min, _manualTimers[i].max),
              ),
          ];
        }
      } else if (seg.startsWith('L=')) {
        final vals = _parseIntCsv(seg.substring(2));
        if (vals.length >= 6) {
          _limitParams = [
            for (int i = 0; i < _limitParams.length; i++)
              _limitParams[i].copyWith(
                value: vals[i].clamp(_limitParams[i].min, _limitParams[i].max),
              ),
          ];
          _telemetry =
              _telemetry.copyWith(serviceIntervalHours: _limitParams[5].value);
        }
        if (vals.length >= 8) {
          _openWireProtection = vals[6] == 1;
          _faultBuzzerAlarm = vals[7] == 1;
        }
      }
    }
    _captureSettingsSnapshot();
    _safeNotify();
  }

  List<int> _parseIntCsv(String csv) {
    return csv
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();
  }

  static int _asIntStatic(dynamic v) {
    if (v is int) return v;
    if (v is double) return v.round();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  static double? _asDoubleStatic(dynamic v) {
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v?.toString() ?? '');
  }

  // ===================== GITHUB OTA UPDATE ===============================

  static bool isTrustedApkUri(Uri? uri) {
    if (uri == null) return false;
    if (uri.scheme != 'https') return false;
    if (uri.userInfo.isNotEmpty) return false;
    if (uri.host.toLowerCase() != _trustedOtaHost) return false;
    if (!uri.path.startsWith(_trustedOtaPathPrefix)) return false;
    if (!uri.path.toLowerCase().endsWith('.apk')) return false;
    return true;
  }

  static bool isTrustedRedirectUri(Uri? uri) {
    if (uri == null) return false;
    if (uri.scheme != 'https') return false;
    if (uri.userInfo.isNotEmpty) return false;
    return _trustedOtaRedirectHosts.contains(uri.host.toLowerCase());
  }

  static bool isValidSha256Hex(String value) {
    return RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value.trim());
  }

  static bool isVersionNewer(String latest, String current) {
    final a = latest.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final b = current.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final len = a.length > b.length ? a.length : b.length;
    for (int i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av > bv;
    }
    return false;
  }

  Future<OtaUpdateInfo> checkForOtaUpdate() async {
    final pkg = await PackageInfo.fromPlatform();
    final current = pkg.version;
    final currentBuild = int.tryParse(pkg.buildNumber) ?? 0;

    final uri = Uri.parse(
      '$otaVersionUrl?t=${DateTime.now().millisecondsSinceEpoch}',
    );
    final resp = await http
        .get(uri, headers: const {'Cache-Control': 'no-cache'})
        .timeout(const Duration(seconds: 10));

    if (resp.statusCode != 200) {
      throw Exception('Unable to check updates (HTTP ${resp.statusCode})');
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final latest = (data['version'] ?? current).toString().trim();
    final remoteBuild =
        data['build'] is num ? (data['build'] as num).toInt() : 0;
    final apkUrl = (data['apk_url'] ?? data['url'] ?? '').toString().trim();
    final expectedSha = (data['sha256'] ?? '').toString().trim().toLowerCase();
    final notes = (data['notes'] ?? data['changelog'] ?? '').toString().trim();
    final force = data['force'] == true;

    final parsedApkUri = Uri.tryParse(apkUrl);
    final versionIsNewer = isVersionNewer(latest, current) ||
        (latest == current && remoteBuild > currentBuild);
    final available = versionIsNewer &&
        isTrustedApkUri(parsedApkUri) &&
        isValidSha256Hex(expectedSha);

    return OtaUpdateInfo(
      currentVersion: current,
      latestVersion: latest,
      apkUrl: available ? apkUrl : '',
      sha256: available ? expectedSha : '',
      notes: notes,
      updateAvailable: available,
      force: force,
    );
  }

  Future<http.StreamedResponse> _sendValidatedOtaGet(
    http.Client client,
    Uri initialUri,
  ) async {
    Uri current = initialUri;
    for (int hop = 0; hop < 5; hop++) {
      final request = http.Request('GET', current)..followRedirects = false;
      final response = await client.send(request).timeout(
            const Duration(seconds: 20),
          );
      final code = response.statusCode;
      if (code == 301 || code == 302 || code == 303 || code == 307 || code == 308) {
        final location = response.headers['location'] ?? '';
        await response.stream.drain<void>();
        final next = current.resolve(location);
        if (!isTrustedRedirectUri(next)) {
          throw Exception('Blocked untrusted update redirect');
        }
        current = next;
        continue;
      }
      if (code != 200) {
        throw Exception('Download failed (HTTP $code)');
      }
      return response;
    }
    throw Exception('Too many update redirects');
  }

  Future<void> downloadAndInstallApk(
    String url, {
    String expectedSha256 = '',
    void Function(double progress)? onProgress,
  }) async {
    final uri = Uri.tryParse(url);
    if (!isTrustedApkUri(uri)) {
      throw Exception('Untrusted update URL');
    }
    final targetSha = expectedSha256.trim().toLowerCase();
    if (!isValidSha256Hex(targetSha)) {
      throw Exception('Missing update integrity checksum');
    }

    if (Platform.isAndroid) {
      final status = await Permission.requestInstallPackages.status;
      if (status.isDenied) {
        await Permission.requestInstallPackages.request();
      }
    }

    final client = http.Client();
    File? apkFile;
    IOSink? sink;
    try {
      final response = await _sendValidatedOtaGet(client, uri!);
      final total = response.contentLength ?? 0;
      final dir = await getTemporaryDirectory();
      apkFile = File('${dir.path}/zynvo_update.apk');
      if (await apkFile.exists()) {
        await apkFile.delete();
      }
      sink = apkFile.openWrite();

      final digestSink = _DigestSink();
      final hashInput = sha256.startChunkedConversion(digestSink);

      int received = 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        hashInput.add(chunk);
        received += chunk.length;
        if (total > 0 && onProgress != null) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      }
      hashInput.close();
      await sink.flush();
      await sink.close();
      sink = null;

      if (received == 0) {
        throw Exception('Downloaded file is empty');
      }

      final actualSha = digestSink.value?.toString().toLowerCase() ?? '';
      if (!constantTimeEquals(actualSha, targetSha)) {
        throw Exception('Security check failed: APK checksum mismatch');
      }

      final openRes = await OpenFilex.open(apkFile.path);
      if (openRes.type != ResultType.done) {
        throw Exception('Could not open installer: ${openRes.message}');
      }
    } catch (_) {
      try {
        await sink?.close();
        if (apkFile != null && await apkFile.exists()) {
          await apkFile.delete();
        }
      } catch (_) {}
      rethrow;
    } finally {
      client.close();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelReconnect();
    _stopTelemetryWatchdog();
    _stopSettingsAutoLock();
    _rssiTimer?.cancel();
    _scanSub?.cancel();
    _connSub?.cancel();
    _rxSub?.cancel();
    _failPendingCompleters();
    super.dispose();
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
