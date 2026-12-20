import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/controller_models.dart';

enum PinAuthStatus { ok, badPin, locked, noPinSet, notConnected, timeout }

class PinAuthResult {
  final PinAuthStatus status;
  final String message;

  const PinAuthResult(this.status, this.message);
}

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
    return SavedController(
      deviceId: (map['deviceId'] ?? '').toString(),
      bleName: (map['bleName'] ?? 'ZYNVO-DG').toString(),
      customName: (map['customName'] ?? map['bleName'] ?? 'ZYNVO-DG').toString(),
    );
  }
}

class BleControllerService extends ChangeNotifier {
  static const String serviceUuid = '4fafc201-1fb5-459e-8fcc-c5c9c331914b';
  static const String txCharUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a9';
  static const String rxCharUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a8';
  static const String otaVersionUrl =
      'https://raw.githubusercontent.com/indiansouth70-lang/zyvolt-updates/main/version.json';

  static const String _prefLastDeviceId = 'zynvo_last_device_id';
  static const String _prefLastDeviceName = 'zynvo_last_device_name';
  static const String _prefSavedControllers = 'zynvo_saved_controllers_v1';

  ControllerTelemetry _telemetry = ControllerTelemetry.offline();
  ControllerTelemetry get telemetry => _telemetry;

  List<SavedController> _savedControllers = [];
  List<SavedController> get savedControllers =>
      List.unmodifiable(_savedControllers);

  String? _connectedDeviceId;
  String? get connectedDeviceId => _connectedDeviceId;

  List<ControllerParam> _autoTimers = ZynvoDefaults.autoTimers();
  List<ControllerParam> get autoTimers => List.unmodifiable(_autoTimers);

  List<ControllerParam> _manualTimers = ZynvoDefaults.manualTimers();
  List<ControllerParam> get manualTimers => List.unmodifiable(_manualTimers);

  List<ControllerParam> _limitParams = ZynvoDefaults.limitParams();
  List<ControllerParam> get limitParams => List.unmodifiable(_limitParams);

  bool _openWireProtection = true;
  bool get openWireProtection => _openWireProtection;

  bool _faultBuzzerAlarm = true;
  bool get faultBuzzerAlarm => _faultBuzzerAlarm;

  bool _settingsUnlocked = false;
  bool get settingsUnlocked => _settingsUnlocked;

  String? _sessionVerifiedPin;
  String? get sessionVerifiedPin => _sessionVerifiedPin;

  bool _isScanning = false;
  bool get isScanning => _isScanning;

  bool _isConnecting = false;
  bool get isConnecting => _isConnecting;

  String _lastDeviceName = 'No Controller';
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

  String _rxBuffer = '';
  int _lastFaultCode = 0;

  Completer<PinAuthResult>? _authCompleter;
  Completer<bool>? _pinChangeCompleter;
  Completer<bool>? _settingsSaveCompleter;

  String? _toastMessage;
  String? get toastMessage => _toastMessage;
  int _toastNonce = 0;
  int get toastNonce => _toastNonce;

  BleControllerService() {
    _loadSavedData();
  }

  Future<void> _loadSavedData() async {
    final prefs = await SharedPreferences.getInstance();
    _lastDeviceName = prefs.getString(_prefLastDeviceName) ?? 'ZYNVO-DG-01';
    final rawList = prefs.getString(_prefSavedControllers);
    if (rawList != null && rawList.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawList) as List<dynamic>;
        _savedControllers = decoded
            .whereType<Map<String, dynamic>>()
            .map(SavedController.fromJson)
            .where((c) => c.deviceId.isNotEmpty)
            .toList();
      } catch (_) {}
    }
    _telemetry = _telemetry.copyWith(deviceName: _lastDeviceName);
    notifyListeners();
  }

  Future<void> _persistSavedControllers() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded =
        jsonEncode(_savedControllers.map((c) => c.toJson()).toList());
    await prefs.setString(_prefSavedControllers, encoded);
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
    if (_connectedDeviceId == deviceId) {
      _lastDeviceName = trimmed;
      _telemetry = _telemetry.copyWith(deviceName: trimmed);
    }
    await _persistSavedControllers();
    notifyListeners();
  }

  Future<void> renameSavedController(String deviceId, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final idx = _savedControllers.indexWhere((c) => c.deviceId == deviceId);
    if (idx < 0) return;
    _savedControllers[idx] = _savedControllers[idx].copyWith(customName: trimmed);
    if (_connectedDeviceId == deviceId) {
      _lastDeviceName = trimmed;
      _telemetry = _telemetry.copyWith(deviceName: trimmed);
    }
    await _persistSavedControllers();
    _emitToast('Controller renamed');
    notifyListeners();
  }

  Future<void> removeSavedController(String deviceId) async {
    if (_connectedDeviceId == deviceId) {
      await disconnect(silent: true);
    }
    _savedControllers.removeWhere((c) => c.deviceId == deviceId);
    await _persistSavedControllers();
    _emitToast('Controller removed');
    notifyListeners();
  }

  Future<bool> connectToSavedController(SavedController unit) async {
    final permitted = await _ensureBlePermissions();
    if (!permitted) return false;
    final dev = BluetoothDevice.fromId(unit.deviceId);
    return connectToDevice(dev, customName: unit.customName);
  }

  void _emitToast(String msg) {
    _toastMessage = msg;
    _toastNonce++;
    notifyListeners();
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
    if (_events.length > 60) {
      _events.removeRange(60, _events.length);
    }
  }

  Future<bool> _ensureBlePermissions() async {
    if (!Platform.isAndroid) return true;
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();

    final scanOk = statuses[Permission.bluetoothScan]?.isGranted ?? false;
    final connOk = statuses[Permission.bluetoothConnect]?.isGranted ?? false;
    if (!scanOk || !connOk) {
      _emitToast('Bluetooth permission required');
      return false;
    }
    return true;
  }

  Future<void> startScan() async {
    if (_isScanning) return;
    final permitted = await _ensureBlePermissions();
    if (!permitted) return;

    final state = await FlutterBluePlus.adapterState.first;
    if (state != BluetoothAdapterState.on) {
      _emitToast('Turn on Bluetooth');
      return;
    }

    _scanResults.clear();
    _isScanning = true;
    notifyListeners();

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
      notifyListeners();
    });

    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 8));
    } catch (_) {
      _emitToast('Scan failed');
    } finally {
      _isScanning = false;
      notifyListeners();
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
    if (!_isScanning) return;
    await FlutterBluePlus.stopScan();
    _isScanning = false;
    notifyListeners();
  }

  Future<bool> connectToDevice(
    BluetoothDevice device, {
    String? customName,
  }) async {
    await stopScan();
    await disconnect(silent: true);

    _isConnecting = true;
    notifyListeners();

    try {
      await device.connect(
        autoConnect: false,
        timeout: const Duration(seconds: 12),
      );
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
        _isConnecting = false;
        _emitToast('Incompatible BLE controller');
        notifyListeners();
        return false;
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

      final id = device.remoteId.str;
      final bleName = device.platformName.trim().isNotEmpty
          ? device.platformName.trim()
          : 'ZYNVO-DG-01';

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

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastDeviceId, id);
      await prefs.setString(_prefLastDeviceName, displayName);
      _connectedDeviceId = id;
      _lastDeviceName = displayName;

      _telemetry = _telemetry.copyWith(
        connected: true,
        deviceName: displayName,
        engineState: EngineState.standby,
        rssi: -58,
      );
      _isConnecting = false;
      _logEvent('BLE Linked', 'Connected to $displayName');
      _emitToast('Connected to $displayName');
      notifyListeners();

      _startRssiPolling();
      await sendCommand('SYS:STATUS');
      await Future.delayed(const Duration(milliseconds: 180));
      await sendCommand('SET:GET');
      return true;
    } catch (_) {
      _isConnecting = false;
      _emitToast('Connection failed');
      notifyListeners();
      return false;
    }
  }

  void _startRssiPolling() {
    _rssiTimer?.cancel();
    _rssiTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_device == null || !_telemetry.connected) return;
      try {
        final rssi = await _device!.readRssi();
        _telemetry = _telemetry.copyWith(rssi: rssi);
        notifyListeners();
      } catch (_) {}
    });
  }

  void _handleUnexpectedDisconnect() {
    _rssiTimer?.cancel();
    _rxSub?.cancel();
    _txChar = null;
    _rxChar = null;
    _device = null;
    _connectedDeviceId = null;
    lockSettings(silent: true);
    if (_telemetry.connected) {
      _logEvent('BLE Disconnected', _telemetry.deviceName);
      _emitToast('Controller disconnected');
    }
    _telemetry = ControllerTelemetry.offline(deviceName: _lastDeviceName);
    notifyListeners();
  }

  Future<void> disconnect({bool silent = false}) async {
    _rssiTimer?.cancel();
    await _connSub?.cancel();
    await _rxSub?.cancel();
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
    _telemetry = ControllerTelemetry.offline(deviceName: _lastDeviceName);
    if (!silent) {
      _logEvent('BLE Disconnected', 'Disconnected manually');
      _emitToast('Disconnected');
    }
    notifyListeners();
  }

  Future<bool> sendCommand(String cmd) async {
    if (_txChar == null || !_telemetry.connected) {
      _emitToast('Controller offline');
      return false;
    }
    try {
      final bytes = utf8.encode('${cmd.trim()}\n');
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
    final cmd = pin != null ? 'SRV:RESET:$pin' : 'SRV:RESET';
    if (await sendCommand(cmd)) {
      _telemetry = _telemetry.copyWith(serviceUsedMinutes: 0);
      _logEvent('Service Reset', 'Controller service timer cleared');
      _emitToast('Service counter reset');
      notifyListeners();
    }
  }

  Future<void> resetRuntimeCounter() async {
    final pin = _sessionVerifiedPin;
    final cmd = pin != null ? 'RUN:RESET:$pin' : 'RUN:RESET';
    if (await sendCommand(cmd)) {
      _telemetry = _telemetry.copyWith(runMinutes: 0);
      _logEvent('Runtime Reset', 'Controller runtime log cleared');
      _emitToast('Runtime log reset');
      notifyListeners();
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
        notifyListeners();
        await sendCommand('SET:GET');
      }
      return result;
    } finally {
      _authCompleter = null;
    }
  }

  void lockSettings({bool silent = false}) {
    final wasUnlocked = _settingsUnlocked;
    _settingsUnlocked = false;
    _sessionVerifiedPin = null;
    if (wasUnlocked) {
      if (!silent) _emitToast('Settings locked');
      notifyListeners();
    }
  }

  Future<bool> changeControllerPin(String newPin) async {
    if (!_settingsUnlocked || _sessionVerifiedPin == null) return false;
    if (newPin.length != 4) return false;

    _pinChangeCompleter = Completer<bool>();
    final sent = await sendCommand('PIN:SET:$_sessionVerifiedPin:$newPin');
    if (!sent) {
      _pinChangeCompleter = null;
      return false;
    }

    try {
      final ok = await _pinChangeCompleter!.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => false,
      );
      if (ok) {
        _sessionVerifiedPin = newPin;
        _logEvent('PIN Updated', 'Controller password updated');
        _emitToast('Controller PIN updated');
        notifyListeners();
      } else {
        _emitToast('PIN update rejected');
      }
      return ok;
    } finally {
      _pinChangeCompleter = null;
    }
  }

  Future<bool> resetControllerPinToDefault() async {
    if (!_settingsUnlocked || _sessionVerifiedPin == null) return false;

    _pinChangeCompleter = Completer<bool>();
    final sent = await sendCommand('PIN:RESET:$_sessionVerifiedPin');
    if (!sent) {
      _pinChangeCompleter = null;
      return false;
    }

    try {
      final ok = await _pinChangeCompleter!.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => false,
      );
      if (ok) {
        _sessionVerifiedPin = '9800';
        _logEvent('PIN Reset', 'Controller password reset to 9800');
        _emitToast('PIN reset to 9800');
        notifyListeners();
      } else {
        _emitToast('PIN reset failed');
      }
      return ok;
    } finally {
      _pinChangeCompleter = null;
    }
  }

  // ===================== SETTINGS EDIT & CONTROLLER SYNC =================

  void updateAutoParam(String id, int value) {
    _autoTimers = _autoTimers
        .map((p) => p.id == id ? p.copyWith(value: value.clamp(p.min, p.max)) : p)
        .toList();
    notifyListeners();
  }

  void updateManualParam(String id, int value) {
    _manualTimers = _manualTimers
        .map((p) => p.id == id ? p.copyWith(value: value.clamp(p.min, p.max)) : p)
        .toList();
    notifyListeners();
  }

  void updateLimitParam(String id, int value) {
    _limitParams = _limitParams
        .map((p) => p.id == id ? p.copyWith(value: value.clamp(p.min, p.max)) : p)
        .toList();
    if (id == 'service_int') {
      _telemetry = _telemetry.copyWith(serviceIntervalHours: value);
    }
    notifyListeners();
  }

  void setOpenWireProtection(bool enabled) {
    _openWireProtection = enabled;
    notifyListeners();
  }

  void setFaultBuzzerAlarm(bool enabled) {
    _faultBuzzerAlarm = enabled;
    notifyListeners();
  }

  void restoreDefaultSettings() {
    _autoTimers = ZynvoDefaults.autoTimers();
    _manualTimers = ZynvoDefaults.manualTimers();
    _limitParams = ZynvoDefaults.limitParams();
    _openWireProtection = true;
    _faultBuzzerAlarm = true;
    _emitToast('Defaults restored');
    notifyListeners();
  }

  Future<bool> saveSettingsToController() async {
    if (!_settingsUnlocked || _sessionVerifiedPin == null) {
      _emitToast('Unlock settings first');
      return false;
    }
    if (!_telemetry.connected) {
      _emitToast('Controller offline');
      return false;
    }

    final pin = _sessionVerifiedPin!;
    final autoCsv = _autoTimers.map((e) => e.value).join(',');
    final manCsv = _manualTimers.map((e) => e.value).join(',');
    final limCsv = _limitParams.map((e) => e.value).join(',');
    final ow = _openWireProtection ? 1 : 0;
    final bz = _faultBuzzerAlarm ? 1 : 0;

    _settingsSaveCompleter = Completer<bool>();
    await sendCommand('SET:AUTO:$pin:$autoCsv');
    await Future.delayed(const Duration(milliseconds: 140));
    await sendCommand('SET:MAN:$pin:$manCsv');
    await Future.delayed(const Duration(milliseconds: 140));
    await sendCommand('SET:LIM:$pin:$limCsv,$ow,$bz');

    try {
      final ok = await _settingsSaveCompleter!.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => true,
      );
      _logEvent('Settings Saved', 'Synced to controller NVS');
      _emitToast(ok ? 'Settings saved to controller' : 'Save error');
      return ok;
    } finally {
      _settingsSaveCompleter = null;
    }
  }

  // ===================== BLE RX PARSER ===================================

  void _onBleBytes(List<int> bytes) {
    final chunk = utf8.decode(bytes, allowMalformed: true);
    _rxBuffer += chunk;

    while (_rxBuffer.contains('\n')) {
      final idx = _rxBuffer.indexOf('\n');
      final line = _rxBuffer.substring(0, idx).trim();
      _rxBuffer = _rxBuffer.substring(idx + 1);
      if (line.isNotEmpty) {
        _handleBleLine(line);
      }
    }
  }

  void _handleBleLine(String line) {
    if (line.startsWith('{') && line.endsWith('}')) {
      _parseTelemetryJson(line);
      return;
    }

    if (line == 'AUTH:OK') {
      _completeAuth(const PinAuthResult(PinAuthStatus.ok, 'Unlocked'));
      return;
    }
    if (line == 'AUTH:BAD') {
      _completeAuth(const PinAuthResult(PinAuthStatus.badPin, 'Incorrect PIN'));
      return;
    }
    if (line == 'AUTH:LOCKED') {
      _completeAuth(
        const PinAuthResult(PinAuthStatus.locked, 'Locked for 60s'),
      );
      return;
    }
    if (line == 'AUTH:NOPIN') {
      _completeAuth(
        const PinAuthResult(PinAuthStatus.noPinSet, 'PIN not set on unit'),
      );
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
      if (_settingsSaveCompleter != null &&
          !_settingsSaveCompleter!.isCompleted) {
        _settingsSaveCompleter!.complete(true);
      }
      return;
    }
    if (line == 'SET:ERR') {
      if (_settingsSaveCompleter != null &&
          !_settingsSaveCompleter!.isCompleted) {
        _settingsSaveCompleter!.complete(false);
      }
      return;
    }
    if (line.startsWith('SETDATA:')) {
      _parseSettingsPacket(line.substring(8));
    }
  }

  void _completeAuth(PinAuthResult result) {
    if (_authCompleter != null && !_authCompleter!.isCompleted) {
      _authCompleter!.complete(result);
    }
  }

  void _parseTelemetryJson(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;

      final modeStr = (map['m'] ?? 'AUTO').toString().toUpperCase();
      final engStr = (map['e'] ?? 'OFF').toString().toUpperCase();
      final loadStr = (map['l'] ?? 'NONE').toString().toUpperCase();

      final mode = switch (modeStr) {
        'MANUAL' => ControlMode.manual,
        'OFF' => ControlMode.off,
        _ => ControlMode.auto,
      };

      final engState = switch (engStr) {
        'CRANK' || 'CRANKING' || 'START' => EngineState.cranking,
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

      final mv = _asInt(map['mv']);
      final gv = _asInt(map['gv']);
      final mp = _asInt(map['mp']) == 1;
      final dp = _asInt(map['dp']) == 1;
      final faultCode = _asInt(map['f']);
      final faultText = (map['s'] ?? '').toString().trim();

      final runMin = map.containsKey('rm')
          ? _asInt(map['rm'])
          : (map.containsKey('runMin')
              ? _asInt(map['runMin'])
              : _telemetry.runMinutes);

      final srvMin = map.containsKey('sm')
          ? _asInt(map['sm'])
          : (map.containsKey('srvMin')
              ? _asInt(map['srvMin'])
              : _telemetry.serviceUsedMinutes);

      final srvInt = map.containsKey('si')
          ? _asInt(map['si'])
          : _telemetry.serviceIntervalHours;

      if (faultCode != 0 && faultCode != _lastFaultCode) {
        _logEvent(
          faultText.isNotEmpty ? faultText : 'Fault #$faultCode',
          'Mains ${mv}V · DG ${gv}V',
          isFault: true,
        );
      }
      _lastFaultCode = faultCode;

      _telemetry = _telemetry.copyWith(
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
        serviceIntervalHours:
            srvInt > 0 ? srvInt : _telemetry.serviceIntervalHours,
      );
      notifyListeners();
    } catch (_) {}
  }

  void _parseSettingsPacket(String payload) {
    final segments = payload.split(';');
    for (final seg in segments) {
      if (seg.startsWith('A=')) {
        final vals = _parseIntCsv(seg.substring(2));
        if (vals.length >= 8) {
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
    notifyListeners();
  }

  List<int> _parseIntCsv(String csv) {
    return csv
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toList();
  }

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is double) return v.round();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  // ===================== GITHUB OTA UPDATE ===============================

  Future<OtaUpdateInfo> checkForOtaUpdate() async {
    final pkg = await PackageInfo.fromPlatform();
    final current = pkg.version;

    final resp = await http
        .get(Uri.parse(otaVersionUrl))
        .timeout(const Duration(seconds: 10));

    if (resp.statusCode != 200) {
      throw Exception('Unable to check updates');
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final latest = (data['version'] ?? current).toString().trim();
    final apkUrl = (data['apk_url'] ?? data['url'] ?? '').toString().trim();
    final notes = (data['notes'] ?? data['changelog'] ?? '').toString().trim();

    final available = _isVersionNewer(latest, current) && apkUrl.isNotEmpty;
    return OtaUpdateInfo(
      currentVersion: current,
      latestVersion: latest,
      apkUrl: apkUrl,
      notes: notes,
      updateAvailable: available,
    );
  }

  Future<void> downloadAndInstallApk(
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(url));
      final response = await client.send(request);
      final total = response.contentLength ?? 0;

      final dir = await getTemporaryDirectory();
      final apkFile = File('${dir.path}/zynvo_update.apk');
      final sink = apkFile.openWrite();

      int received = 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0 && onProgress != null) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.close();
      await OpenFilex.open(apkFile.path);
    } finally {
      client.close();
    }
  }

  bool _isVersionNewer(String latest, String current) {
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

  @override
  void dispose() {
    _rssiTimer?.cancel();
    _scanSub?.cancel();
    _connSub?.cancel();
    _rxSub?.cancel();
    super.dispose();
  }
}
