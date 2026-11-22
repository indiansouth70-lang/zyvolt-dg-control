import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class BleLink extends ChangeNotifier {
  static final Guid serviceUuid = Guid('4fafc201-1fb5-459e-8fcc-c5c9c331914b');
  static final Guid statusUuid  = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a8');
  static final Guid commandUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a9');

  final String deviceName;
  final String pairPassword;

  BleLink(this.deviceName, {this.pairPassword = ''}) {
    _startAdapterMonitor();
  }

  String status = 'Not connected';
  String lastLine = '-';
  int updates = 0;
  bool busy = false;
  bool connected = false;
  bool bluetoothOff = false;
  int? rssi;

  bool paired = false;
  bool pinLocked = false;
  String lastAuthResult = '';
  String lastPairResult = '';

  String mode = 'AUTO';
  String engineState = 'OFF';
  String loadSource = 'NONE';
  int mainsVolt = 0;
  int dgVolt = 0;
  bool mainsPresent = false;
  bool dgPresent = false;
  int faultCode = 0;
  String systemText = 'OFFLINE';

  List<int>? remoteAutoSettings;
  List<int>? remoteManSettings;
  int settingsVersion = 0;

  bool get hasTelemetry => updates > 0;
  bool get isAutoMode => mode == 'AUTO';
  bool get isDgRunning => engineState == 'RUN' || engineState == 'CONFIRM';
  int get activeVolt => loadSource == 'MAINS'
      ? mainsVolt
      : (loadSource == 'DG' ? dgVolt : 0);

  int get signalBars {
    final r = rssi;
    if (!connected || r == null) return 0;
    if (r >= -62) return 4;
    if (r >= -74) return 3;
    if (r >= -85) return 2;
    return 1;
  }

  String get signalLabel {
    switch (signalBars) {
      case 4:
        return 'STRONG';
      case 3:
        return 'GOOD';
      case 2:
        return 'FAIR';
      case 1:
        return 'WEAK';
      default:
        return '';
    }
  }

  bool _disposed = false;
  bool _manualDisconnect = false;
  BluetoothDevice? _device;
  BluetoothCharacteristic? _commandChar;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<List<int>>? _valueSub;
  Timer? _reconnectTimer;
  Timer? _rssiTimer;
  String _rxBuf = '';

  Completer<String>? _pairCompleter;
  Completer<String>? _authCompleter;
  Completer<String>? _saveCompleter;

  void _update(VoidCallback fn) {
    if (_disposed) return;
    fn();
    notifyListeners();
  }

  void _completePending(Completer<String>? c, String result) {
    if (c != null && !c.isCompleted) {
      c.complete(result);
    }
  }

  void _startAdapterMonitor() {
    _adapterSub = FlutterBluePlus.adapterState.listen((state) {
      if (_disposed) return;
      final isOff = state == BluetoothAdapterState.off ||
          state == BluetoothAdapterState.turningOff;
      if (bluetoothOff != isOff) {
        _update(() {
          bluetoothOff = isOff;
          if (isOff && !connected) {
            status = 'Bluetooth is OFF';
          }
        });
      }
      if (state == BluetoothAdapterState.on &&
          !connected &&
          !busy &&
          !_manualDisconnect) {
        connect();
      }
    });
  }

  Future<void> turnOnBluetooth() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await FlutterBluePlus.turnOn();
      } catch (_) {
        _update(() => status = 'Please turn ON Bluetooth from phone settings');
      }
    }
  }

  void _startRssiPolling() {
    _rssiTimer?.cancel();
    _rssiTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_disposed || !connected || _device == null) return;
      try {
        final v = await _device!.readRssi();
        if (!_disposed && connected) {
          _update(() => rssi = v);
        }
      } catch (_) {}
    });
  }

  void _stopRssiPolling() {
    _rssiTimer?.cancel();
    _rssiTimer = null;
  }

  void _scheduleReconnect() {
    if (_disposed || _manualDisconnect) return;
    if (_reconnectTimer?.isActive ?? false) return;
    _reconnectTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_disposed || _manualDisconnect || connected) {
        _cancelReconnect();
        return;
      }
      if (!busy && !bluetoothOff) {
        connect();
      }
    });
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  static String _nameOf(ScanResult r) {
    final adv = r.advertisementData.advName;
    return (adv.isNotEmpty ? adv : r.device.platformName).trim().toLowerCase();
  }

  List<int>? _parseIntList(String csv, int expectedLen) {
    final parts = csv.split(',');
    if (parts.length != expectedLen) return null;
    final out = <int>[];
    for (final p in parts) {
      final v = int.tryParse(p.trim());
      if (v == null) return null;
      out.add(v);
    }
    return out;
  }

  void _parseSettingsPacket(String payload) {
    List<int>? parsedAuto;
    List<int>? parsedMan;

    for (final seg in payload.split(';')) {
      final s = seg.trim();
      if (s.startsWith('A=')) {
        parsedAuto = _parseIntList(s.substring(2), 9);
      } else if (s.startsWith('M=')) {
        parsedMan = _parseIntList(s.substring(2), 8);
      }
    }

    if (parsedAuto != null) remoteAutoSettings = parsedAuto;
    if (parsedMan != null) remoteManSettings = parsedMan;
    if (parsedAuto != null || parsedMan != null) {
      settingsVersion++;
    }
  }

  void _parseLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;

    _update(() {
      lastLine = trimmed;

      // 1. Pairing responses from ESP32
      if (trimmed == 'PAIR:OK') {
        paired = true;
        lastPairResult = 'OK';
        _completePending(_pairCompleter, 'OK');
        return;
      }
      if (trimmed.startsWith('PAIR:FAIL') || trimmed == 'PAIR:LOCKED') {
        paired = false;
        lastPairResult = trimmed;
        _completePending(_pairCompleter, trimmed);
        return;
      }
      if (trimmed == 'ERR:UNPAIRED') {
        paired = false;
        lastPairResult = trimmed;
        status = 'Controller password required';
        return;
      }

      // 2. Technician PIN responses from Controller
      if (trimmed == 'AUTH:OK') {
        pinLocked = false;
        lastAuthResult = 'AUTH:OK';
        _completePending(_authCompleter, 'AUTH:OK');
        return;
      }
      if (trimmed == 'AUTH:LOCKED') {
        pinLocked = true;
        lastAuthResult = 'AUTH:LOCKED';
        _completePending(_authCompleter, 'AUTH:LOCKED');
        _completePending(_saveCompleter, 'AUTH:LOCKED');
        return;
      }
      if (trimmed == 'AUTH:BAD' ||
          trimmed.startsWith('AUTH:FAIL') ||
          trimmed == 'AUTH:NOPIN') {
        lastAuthResult = trimmed;
        _completePending(_authCompleter, trimmed);
        _completePending(_saveCompleter, trimmed);
        return;
      }

      // 3. Settings save / read packets
      if (trimmed == 'SET:SAVED') {
        _completePending(_saveCompleter, 'OK');
        return;
      }
      if (trimmed == 'SET:ERR') {
        _completePending(_saveCompleter, 'SET:ERR');
        return;
      }
      if (trimmed.startsWith('SETDATA:')) {
        _parseSettingsPacket(trimmed.substring(8));
        _completePending(_saveCompleter, 'OK');
        return;
      }

      // 4. Live Telemetry JSON
      updates++;

      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        try {
          final Map<String, dynamic> data =
              jsonDecode(trimmed) as Map<String, dynamic>;
          if (data['m'] is String) mode = (data['m'] as String).toUpperCase();
          if (data['e'] is String) {
            engineState = (data['e'] as String).toUpperCase();
          }
          if (data['l'] is String) {
            loadSource = (data['l'] as String).toUpperCase();
          }
          if (data['mv'] is num) mainsVolt = (data['mv'] as num).round();
          if (data['gv'] is num) dgVolt = (data['gv'] as num).round();
          if (data['mp'] is num) mainsPresent = (data['mp'] as num) != 0;
          if (data['dp'] is num) dgPresent = (data['dp'] as num) != 0;
          if (data['f'] is num) faultCode = (data['f'] as num).round();
          if (data['s'] is String) systemText = data['s'] as String;
        } catch (_) {}
      }
    });
  }

  void _onValue(List<int> bytes) {
    final chunk = utf8.decode(bytes, allowMalformed: true);
    if (!chunk.contains('\n') &&
        chunk.trim().startsWith('{') &&
        chunk.trim().endsWith('}')) {
      _parseLine(chunk);
      return;
    }

    _rxBuf += chunk;
    final parts = _rxBuf.split(RegExp(r'\r?\n'));
    _rxBuf = parts.removeLast();
    for (final line in parts) {
      _parseLine(line);
    }
  }

  String _friendlyError(Object e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('permission')) {
      return 'Allow Nearby Devices permission in Settings';
    }
    if (msg.contains('timeout')) {
      return 'Connection timed out';
    }
    return 'Connection failed';
  }

  Future<void> connect() async {
    if (busy || connected) return;
    _manualDisconnect = false;
    final target = deviceName.trim().toLowerCase();
    _update(() {
      busy = true;
      paired = false;
      status = 'Checking Bluetooth...';
      lastLine = '-';
      updates = 0;
      _rxBuf = '';
    });

    try {
      if (!await FlutterBluePlus.isSupported) {
        _update(() => status = 'Bluetooth is not supported on this phone');
        return;
      }

      final adapter = await FlutterBluePlus.adapterState
          .where((s) => s != BluetoothAdapterState.unknown)
          .first
          .timeout(const Duration(seconds: 5));
      if (adapter != BluetoothAdapterState.on) {
        _update(() {
          bluetoothOff = true;
          status = 'Bluetooth is OFF';
        });
        return;
      }

      _update(() {
        bluetoothOff = false;
        status = 'Searching for $deviceName...';
      });

      final found = Completer<ScanResult?>();
      String? scanError;

      await _scanSub?.cancel();
      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        for (final r in results) {
          if (_nameOf(r) == target && !found.isCompleted) {
            found.complete(r);
          }
        }
      });

      FlutterBluePlus.startScan(timeout: const Duration(seconds: 10))
          .catchError((Object e) {
        scanError = e.toString();
        if (!found.isCompleted) found.complete(null);
      });

      final hit = await found.future
          .timeout(const Duration(seconds: 12), onTimeout: () => null);

      await _scanSub?.cancel();
      _scanSub = null;
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}

      if (hit == null) {
        _update(() {
          if (scanError != null) {
            status = scanError!.toLowerCase().contains('permission')
                ? 'Allow Nearby Devices permission in Settings'
                : 'Unable to scan for $deviceName';
          } else {
            status = '$deviceName not found. Retrying...';
          }
        });
        _scheduleReconnect();
        return;
      }

      final dev = hit.device;
      _device = dev;
      _update(() {
        rssi = hit.rssi;
        status = 'Connecting...';
      });

      await _connSub?.cancel();
      _connSub = dev.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) {
          _stopRssiPolling();
          _valueSub?.cancel();
          _valueSub = null;
          _commandChar = null;
          _completePending(_pairCompleter, 'DISCONNECTED');
          _completePending(_authCompleter, 'DISCONNECTED');
          _completePending(_saveCompleter, 'DISCONNECTED');
          _update(() {
            connected = false;
            paired = false;
            rssi = null;
            status = _manualDisconnect
                ? 'Disconnected'
                : 'Connection lost. Reconnecting...';
            systemText = 'OFFLINE';
          });
          if (!_manualDisconnect) {
            _scheduleReconnect();
          }
        }
      });

      await dev.connect(timeout: const Duration(seconds: 15));

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await dev.requestMtu(185);
        } catch (_) {}
      }

      _update(() => status = 'Syncing with controller...');

      final services = await dev.discoverServices();
      BluetoothCharacteristic? statusChar;
      BluetoothCharacteristic? cmdChar;

      for (final s in services) {
        if (s.uuid == serviceUuid) {
          for (final c in s.characteristics) {
            if (c.uuid == statusUuid) statusChar = c;
            if (c.uuid == commandUuid) cmdChar = c;
          }
        }
      }

      _commandChar = cmdChar;
      _cancelReconnect();

      if (statusChar == null) {
        _update(() {
          connected = true;
          status = 'Connected (Limited status)';
        });
        _startRssiPolling();
        return;
      }

      final first = await statusChar.read();
      if (first.isNotEmpty) {
        _onValue(first);
      }

      await statusChar.setNotifyValue(true);
      await _valueSub?.cancel();
      _valueSub = statusChar.onValueReceived.listen(_onValue);

      _update(() {
        connected = true;
        status = _commandChar != null ? 'Connected' : 'Connected (Read-Only)';
      });
      _startRssiPolling();

      if (_commandChar != null) {
        if (pairPassword.trim().isNotEmpty) {
          await sendPairPassword(pairPassword);
          await Future.delayed(const Duration(milliseconds: 120));
        }
        await sendCommand('SYS:STATUS');
        await Future.delayed(const Duration(milliseconds: 140));
        await sendCommand('SET:GET');
      }
    } catch (e) {
      _stopRssiPolling();
      _update(() {
        connected = false;
        paired = false;
        rssi = null;
        _commandChar = null;
        status = _friendlyError(e);
      });
      _scheduleReconnect();
    } finally {
      _update(() => busy = false);
    }
  }

  Future<String> sendPairPassword(String password) async {
    if (!connected || _commandChar == null) return 'OFFLINE';
    _pairCompleter = Completer<String>();
    final ok = await sendCommand('PAIR:${password.trim()}');
    if (!ok) {
      _completePending(_pairCompleter, 'SEND_FAIL');
      return 'SEND_FAIL';
    }
    return _pairCompleter!.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => 'TIMEOUT',
    );
  }

  Future<String> verifyTechnicianPin(String pin) async {
    if (!connected || _commandChar == null) return 'OFFLINE';
    _authCompleter = Completer<String>();
    final ok = await sendCommand('AUTH:${pin.trim()}');
    if (!ok) {
      _completePending(_authCompleter, 'SEND_FAIL');
      return 'SEND_FAIL';
    }
    return _authCompleter!.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => 'TIMEOUT',
    );
  }

  Future<String> saveRemoteSettings({
    required bool isAuto,
    required String pin,
    required List<int> values,
  }) async {
    if (!connected || _commandChar == null) return 'OFFLINE';
    _saveCompleter = Completer<String>();
    final prefix = isAuto ? 'SET:AUTO' : 'SET:MAN';
    final ok = await sendCommand('$prefix:${pin.trim()}:${values.join(',')}');
    if (!ok) {
      _completePending(_saveCompleter, 'SEND_FAIL');
      return 'SEND_FAIL';
    }
    return _saveCompleter!.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => 'TIMEOUT',
    );
  }

  /// Option B: Used in Add Controller screen to verify Controller Name + Customer Phone Password over BLE.
  /// Returns: 'OK', 'PAIR:FAIL:<n>', 'PAIR:LOCKED', 'NOT_FOUND', 'BT_OFF', 'NO_PERM', 'NO_RESPONSE', or 'ERROR'.
  static Future<String> verifyAndPairController(
    String targetName,
    String password,
  ) async {
    final target = targetName.trim().toLowerCase();
    if (target.isEmpty || password.trim().isEmpty) return 'ERROR';

    BluetoothDevice? dev;
    StreamSubscription<List<ScanResult>>? scanSub;
    StreamSubscription<List<int>>? valSub;

    try {
      if (!await FlutterBluePlus.isSupported) return 'ERROR';
      final adapter = await FlutterBluePlus.adapterState
          .where((s) => s != BluetoothAdapterState.unknown)
          .first
          .timeout(const Duration(seconds: 5));
      if (adapter != BluetoothAdapterState.on) return 'BT_OFF';

      final found = Completer<BluetoothDevice?>();
      String? scanErr;

      scanSub = FlutterBluePlus.scanResults.listen((results) {
        for (final r in results) {
          if (_nameOf(r) == target && !found.isCompleted) {
            found.complete(r.device);
          }
        }
      });

      FlutterBluePlus.startScan(timeout: const Duration(seconds: 9))
          .catchError((Object e) {
        scanErr = e.toString().toLowerCase();
        if (!found.isCompleted) found.complete(null);
      });

      dev = await found.future
          .timeout(const Duration(seconds: 10), onTimeout: () => null);
      await scanSub.cancel();
      scanSub = null;
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}

      if (dev == null) {
        if (scanErr != null && scanErr!.contains('permission')) {
          return 'NO_PERM';
        }
        return 'NOT_FOUND';
      }

      await dev.connect(timeout: const Duration(seconds: 12));
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await dev.requestMtu(185);
        } catch (_) {}
      }

      final services = await dev.discoverServices();
      BluetoothCharacteristic? statusChar;
      BluetoothCharacteristic? cmdChar;
      for (final s in services) {
        if (s.uuid == serviceUuid) {
          for (final c in s.characteristics) {
            if (c.uuid == statusUuid) statusChar = c;
            if (c.uuid == commandUuid) cmdChar = c;
          }
        }
      }

      if (statusChar == null || cmdChar == null) return 'ERROR';

      final resultCompleter = Completer<String>();
      String rxBuf = '';

      await statusChar.setNotifyValue(true);
      valSub = statusChar.onValueReceived.listen((bytes) {
        rxBuf += utf8.decode(bytes, allowMalformed: true);
        final parts = rxBuf.split(RegExp(r'\r?\n'));
        rxBuf = parts.removeLast();
        for (final raw in parts) {
          final line = raw.trim();
          if (line == 'PAIR:OK' && !resultCompleter.isCompleted) {
            resultCompleter.complete('OK');
          } else if ((line.startsWith('PAIR:FAIL') || line == 'PAIR:LOCKED') &&
              !resultCompleter.isCompleted) {
            resultCompleter.complete(line);
          }
        }
      });

      final payload = utf8.encode('PAIR:${password.trim()}\n');
      final useWithoutResp =
          !cmdChar.properties.write && cmdChar.properties.writeWithoutResponse;
      await cmdChar.write(payload, withoutResponse: useWithoutResp);

      return await resultCompleter.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () => 'NO_RESPONSE',
      );
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('permission')) return 'NO_PERM';
      return 'ERROR';
    } finally {
      await scanSub?.cancel();
      await valSub?.cancel();
      try {
        await dev?.disconnect();
      } catch (_) {}
    }
  }

  Future<bool> sendCommand(String cmd) async {
    if (!connected || _commandChar == null) {
      _update(() => status = 'Not ready');
      return false;
    }

    try {
      final bytes = utf8.encode('${cmd.trim()}\n');
      final useWithoutResp = !_commandChar!.properties.write &&
          _commandChar!.properties.writeWithoutResponse;
      await _commandChar!.write(bytes, withoutResponse: useWithoutResp);
      return true;
    } catch (_) {
      _update(() => status = 'Command failed');
      return false;
    }
  }

  Future<void> disconnect() async {
    _manualDisconnect = true;
    _cancelReconnect();
    _stopRssiPolling();
    _completePending(_pairCompleter, 'DISCONNECTED');
    _completePending(_authCompleter, 'DISCONNECTED');
    _completePending(_saveCompleter, 'DISCONNECTED');
    await _valueSub?.cancel();
    _valueSub = null;
    _commandChar = null;
    try {
      await _device?.disconnect();
    } catch (_) {}
    _update(() {
      connected = false;
      paired = false;
      rssi = null;
      status = 'Disconnected';
      systemText = 'OFFLINE';
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelReconnect();
    _stopRssiPolling();
    _completePending(_pairCompleter, 'DISPOSED');
    _completePending(_authCompleter, 'DISPOSED');
    _completePending(_saveCompleter, 'DISPOSED');
    _adapterSub?.cancel();
    _scanSub?.cancel();
    _connSub?.cancel();
    _valueSub?.cancel();
    try {
      _device?.disconnect();
    } catch (_) {}
    super.dispose();
  }
}
