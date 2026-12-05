import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class BleLink extends ChangeNotifier {
  static final Guid serviceUuid = Guid('4fafc201-1fb5-459e-8fcc-c5c9c331914b');
  static final Guid statusUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a8');
  static final Guid commandUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a9');

  static const int _maxRxBufferChars = 2048;

  final String deviceName;
  String pairPassword;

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
  bool pairRejected = false;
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
  bool get requiresPassword => pairPassword.trim().isNotEmpty;
  bool get isReadyForControl => connected && (!requiresPassword || paired);
  bool get isAutoMode => mode == 'AUTO';
  bool get isManualMode => mode == 'MAN' || mode == 'MANUAL';
  bool get isOffMode => mode == 'OFF';
  bool get isCooling => engineState == 'COOL';
  bool get isCranking =>
      engineState == 'CRANK' ||
      engineState == 'START' ||
      engineState == 'PREHEAT';
  bool get isDgRunning =>
      engineState == 'RUN' ||
      engineState == 'CONFIRM' ||
      engineState == 'COOL';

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
        return 'Strong';
      case 3:
        return 'Good';
      case 2:
        return 'Fair';
      case 1:
        return 'Weak';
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
  bool? _pendingSaveIsAuto;
  List<int>? _pendingSaveValues;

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

  bool _listEquals(List<int>? a, List<int>? b) {
    if (a == null || b == null || a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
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
          !_manualDisconnect &&
          !pairRejected) {
        connect();
      }
    });
  }

  Future<void> turnOnBluetooth() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await FlutterBluePlus.turnOn();
      } catch (_) {
        _update(() => status = 'Enable Bluetooth from phone settings');
      }
    }
  }

  Future<void> updatePairPasswordAndReconnect(String newPassword) async {
    pairPassword = newPassword.trim();
    pairRejected = false;
    lastPairResult = '';
    await disconnect();
    _manualDisconnect = false;
    await connect();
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
    if (_disposed || _manualDisconnect || pairRejected) return;
    if (_reconnectTimer?.isActive ?? false) return;
    _reconnectTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_disposed || _manualDisconnect || pairRejected || connected) {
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

  static String nameOf(ScanResult r) {
    final adv = r.advertisementData.advName;
    return (adv.isNotEmpty ? adv : r.device.platformName).trim().toLowerCase();
  }

  static String _sanitizeCmd(String cmd) {
    return cmd.replaceAll(RegExp(r'[\r\n]'), '').trim();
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

    // Complete a pending save ONLY if returned values match what we actually sent
    if (_saveCompleter != null &&
        !_saveCompleter!.isCompleted &&
        _pendingSaveValues != null &&
        _pendingSaveIsAuto != null) {
      final returned = _pendingSaveIsAuto! ? parsedAuto : parsedMan;
      if (_listEquals(returned, _pendingSaveValues)) {
        _pendingSaveValues = null;
        _pendingSaveIsAuto = null;
        _completePending(_saveCompleter, 'OK');
      }
    }
  }

  static bool _isControlToken(String line) {
    return line == 'PAIR:OK' ||
        line.startsWith('PAIR:FAIL') ||
        line == 'PAIR:LOCKED' ||
        line == 'ERR:UNPAIRED' ||
        line == 'AUTH:OK' ||
        line == 'AUTH:LOCKED' ||
        line == 'AUTH:BAD' ||
        line.startsWith('AUTH:FAIL') ||
        line == 'AUTH:NOPIN' ||
        line == 'SET:SAVED' ||
        line == 'SET:ERR' ||
        line.startsWith('SETDATA:') ||
        line.startsWith('OTP:');
  }

  void _parseLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;

    _update(() {
      lastLine = trimmed;

      if (trimmed == 'PAIR:OK') {
        paired = true;
        pairRejected = false;
        lastPairResult = 'OK';
        status = 'Connected';
        _completePending(_pairCompleter, 'OK');
        return;
      }
      if (trimmed.startsWith('PAIR:FAIL') || trimmed == 'PAIR:LOCKED') {
        paired = false;
        pairRejected = true;
        lastPairResult = trimmed;
        status = trimmed == 'PAIR:LOCKED'
            ? 'Pairing locked on controller'
            : 'Wrong controller password';
        _completePending(_pairCompleter, trimmed);
        return;
      }
      if (trimmed == 'ERR:UNPAIRED') {
        paired = false;
        lastPairResult = trimmed;
        status = 'Controller password required';
        _completePending(_authCompleter, 'ERR:UNPAIRED');
        _completePending(_saveCompleter, 'ERR:UNPAIRED');
        return;
      }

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

      if (trimmed == 'SET:SAVED') {
        _pendingSaveValues = null;
        _pendingSaveIsAuto = null;
        _completePending(_saveCompleter, 'OK');
        return;
      }
      if (trimmed == 'SET:ERR') {
        _pendingSaveValues = null;
        _pendingSaveIsAuto = null;
        _completePending(_saveCompleter, 'SET:ERR');
        return;
      }
      if (trimmed.startsWith('SETDATA:')) {
        _parseSettingsPacket(trimmed.substring(8));
        return;
      }

      if (trimmed.startsWith('OTP:')) {
        return;
      }

      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is! Map<String, dynamic>) return;
          updates++;
          if (decoded['m'] is String) {
            mode = (decoded['m'] as String).toUpperCase();
          }
          if (decoded['e'] is String) {
            engineState = (decoded['e'] as String).toUpperCase();
          }
          if (decoded['l'] is String) {
            loadSource = (decoded['l'] as String).toUpperCase();
          }
          if (decoded['mv'] is num) mainsVolt = (decoded['mv'] as num).round();
          if (decoded['gv'] is num) dgVolt = (decoded['gv'] as num).round();
          if (decoded['mp'] is num) mainsPresent = (decoded['mp'] as num) != 0;
          if (decoded['dp'] is num) dgPresent = (decoded['dp'] as num) != 0;
          if (decoded['f'] is num) faultCode = (decoded['f'] as num).round();
          if (decoded['s'] is String) systemText = decoded['s'] as String;
        } catch (_) {}
      }
    });
  }

  void _onValue(List<int> bytes) {
    if (_disposed) return;
    final chunk = utf8.decode(bytes, allowMalformed: true);
    final single = chunk.trim();

    if (!chunk.contains('\n') &&
        ((single.startsWith('{') && single.endsWith('}')) ||
            _isControlToken(single))) {
      _parseLine(single);
      return;
    }

    _rxBuf += chunk;
    if (_rxBuf.length > _maxRxBufferChars) {
      _rxBuf = _rxBuf.substring(_rxBuf.length - _maxRxBufferChars);
    }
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

  Future<bool> _writeRaw(String cleanCmd) async {
    if (_disposed || !connected || _commandChar == null || cleanCmd.isEmpty) {
      _update(() => status = 'Controller not ready');
      return false;
    }
    try {
      final bytes = utf8.encode('$cleanCmd\n');
      final useWithoutResp = !_commandChar!.properties.write &&
          _commandChar!.properties.writeWithoutResponse;
      await _commandChar!.write(bytes, withoutResponse: useWithoutResp);
      return true;
    } catch (_) {
      _update(() => status = 'Command failed');
      return false;
    }
  }

  Future<void> _abortDisposedConnection(BluetoothDevice? dev) async {
    try {
      await _scanSub?.cancel();
      _scanSub = null;
      await _valueSub?.cancel();
      _valueSub = null;
      await _connSub?.cancel();
      _connSub = null;
      await dev?.disconnect();
    } catch (_) {}
  }

  Future<void> connect() async {
    if (_disposed || busy || connected) return;
    _manualDisconnect = false;
    final target = deviceName.trim().toLowerCase();

    _update(() {
      busy = true;
      paired = false;
      pairRejected = false;
      status = 'Checking Bluetooth...';
      lastLine = '-';
      updates = 0;
      _rxBuf = '';
    });

    BluetoothDevice? activeDev;
    try {
      if (!await FlutterBluePlus.isSupported) {
        _update(() => status = 'Bluetooth not supported on this device');
        return;
      }
      if (_disposed) return;

      final adapter = await FlutterBluePlus.adapterState
          .where((s) => s != BluetoothAdapterState.unknown)
          .first
          .timeout(const Duration(seconds: 5));
      if (_disposed) return;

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
          if (nameOf(r) == target && !found.isCompleted) {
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

      if (_disposed) return;

      if (hit == null) {
        _update(() {
          if (scanError != null) {
            status = scanError!.toLowerCase().contains('permission')
                ? 'Allow Nearby Devices permission in Settings'
                : 'Unable to scan for $deviceName';
          } else {
            status = '$deviceName not in range. Retrying...';
          }
        });
        _scheduleReconnect();
        return;
      }

      final dev = hit.device;
      activeDev = dev;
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
            if (!pairRejected) {
              status = _manualDisconnect
                  ? 'Disconnected'
                  : 'Connection lost. Reconnecting...';
            }
            systemText = 'OFFLINE';
          });
          if (!_manualDisconnect && !pairRejected) {
            _scheduleReconnect();
          }
        }
      });

      await dev.connect(timeout: const Duration(seconds: 15));
      if (_disposed) {
        await _abortDisposedConnection(dev);
        return;
      }

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await dev.requestMtu(185);
        } catch (_) {}
      }
      if (_disposed) {
        await _abortDisposedConnection(dev);
        return;
      }

      _update(() => status = 'Syncing with controller...');

      final services = await dev.discoverServices();
      if (_disposed) {
        await _abortDisposedConnection(dev);
        return;
      }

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
          status = 'Connected (Limited telemetry)';
        });
        _startRssiPolling();
        return;
      }

      try {
        final first = await statusChar.read();
        if (first.isNotEmpty) _onValue(first);
      } catch (_) {}
      if (_disposed) {
        await _abortDisposedConnection(dev);
        return;
      }

      await statusChar.setNotifyValue(true);
      await _valueSub?.cancel();
      _valueSub = statusChar.onValueReceived.listen(_onValue);

      _update(() {
        connected = true;
        status = _commandChar != null
            ? 'Verifying controller...'
            : 'Connected (Read-only)';
      });
      _startRssiPolling();

      if (_commandChar != null) {
        final pw = pairPassword.trim();
        if (pw.isNotEmpty) {
          final pairRes = await sendPairPassword(pw);
          if (_disposed) {
            await _abortDisposedConnection(dev);
            return;
          }
          if (pairRes != 'OK') {
            final rejected =
                pairRes.startsWith('PAIR:FAIL') || pairRes == 'PAIR:LOCKED';
            _update(() {
              paired = false;
              pairRejected = rejected;
              if (pairRes == 'PAIR:LOCKED') {
                status = 'Pairing locked on controller';
              } else if (pairRes.startsWith('PAIR:FAIL')) {
                status = 'Wrong controller password';
              } else {
                status = 'Controller verification failed';
              }
            });
            try {
              await dev.disconnect();
            } catch (_) {}
            return;
          }
          await Future.delayed(const Duration(milliseconds: 120));
        } else {
          _update(() {
            paired = true;
            status = 'Connected';
          });
        }

        if (_disposed) {
          await _abortDisposedConnection(dev);
          return;
        }
        await sendCommand('SYS:STATUS');
        await Future.delayed(const Duration(milliseconds: 140));
        if (!_disposed && connected) {
          await sendCommand('SET:GET');
        }
      }
    } catch (e) {
      if (_disposed) {
        await _abortDisposedConnection(activeDev);
        return;
      }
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
    _completePending(_pairCompleter, 'SUPERSEDED');
    final completer = Completer<String>();
    _pairCompleter = completer;

    final ok = await _writeRaw('PAIR:${_sanitizeCmd(password)}');
    if (!ok) {
      _completePending(completer, 'SEND_FAIL');
      return 'SEND_FAIL';
    }
    return completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => 'TIMEOUT',
    );
  }

  Future<String> verifyTechnicianPin(String pin) async {
    if (!connected || _commandChar == null) return 'OFFLINE';
    if (requiresPassword && !paired) return 'ERR:UNPAIRED';
    _completePending(_authCompleter, 'SUPERSEDED');
    final completer = Completer<String>();
    _authCompleter = completer;

    final ok = await sendCommand('AUTH:${_sanitizeCmd(pin)}');
    if (!ok) {
      _completePending(completer, 'SEND_FAIL');
      return 'SEND_FAIL';
    }
    return completer.future.timeout(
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
    if (requiresPassword && !paired) return 'ERR:UNPAIRED';
    _completePending(_saveCompleter, 'SUPERSEDED');
    final completer = Completer<String>();
    _saveCompleter = completer;
    _pendingSaveIsAuto = isAuto;
    _pendingSaveValues = List<int>.from(values);

    final prefix = isAuto ? 'SET:AUTO' : 'SET:MAN';
    final ok = await sendCommand(
      '$prefix:${_sanitizeCmd(pin)}:${values.join(',')}',
    );
    if (!ok) {
      _pendingSaveIsAuto = null;
      _pendingSaveValues = null;
      _completePending(completer, 'SEND_FAIL');
      return 'SEND_FAIL';
    }
    final res = await completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => 'TIMEOUT',
    );
    _pendingSaveIsAuto = null;
    _pendingSaveValues = null;
    return res;
  }

  Future<bool> sendCommand(String cmd) async {
    final clean = _sanitizeCmd(cmd);
    if (clean.isEmpty) return false;
    if (!connected || _commandChar == null) {
      _update(() => status = 'Controller not ready');
      return false;
    }
    if (requiresPassword && !paired && !clean.startsWith('PAIR:')) {
      _update(() => status = 'Controller password required');
      return false;
    }
    return _writeRaw(clean);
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

/// Handles controller password + 6-digit screen OTP verification.
/// Fully cancellable at any stage (scan, connect, or OTP wait).
class BleOtpSession {
  static const int _maxRxBufferChars = 2048;

  BluetoothDevice? _dev;
  BluetoothCharacteristic? _cmdChar;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<List<int>>? _valSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  Completer<BluetoothDevice?>? _scanCompleter;
  Completer<String>? _pending;
  String _rxBuf = '';
  bool _connected = false;
  bool _closed = false;
  bool _cancelled = false;

  String _lastTarget = '';
  String _lastPassword = '';

  bool get isConnected => _connected && _cmdChar != null && !_cancelled;

  void _complete(String val) {
    if (_pending != null && !_pending!.isCompleted) {
      _pending!.complete(val);
    }
  }

  void _onBytes(List<int> bytes) {
    if (_cancelled) return;
    final chunk = utf8.decode(bytes, allowMalformed: true);
    final single = chunk.trim();
    if (!chunk.contains('\n') && _isOtpToken(single)) {
      _complete(single);
      return;
    }

    _rxBuf += chunk;
    if (_rxBuf.length > _maxRxBufferChars) {
      _rxBuf = _rxBuf.substring(_rxBuf.length - _maxRxBufferChars);
    }
    final parts = _rxBuf.split(RegExp(r'\r?\n'));
    _rxBuf = parts.removeLast();
    for (final raw in parts) {
      final line = raw.trim();
      if (_isOtpToken(line)) {
        _complete(line);
      }
    }
  }

  static bool _isOtpToken(String line) {
    return line == 'PAIR:OK' ||
        line.startsWith('PAIR:FAIL') ||
        line == 'PAIR:LOCKED' ||
        line == 'ERR:UNPAIRED' ||
        line == 'OTP:SENT' ||
        line == 'OTP:OK' ||
        line.startsWith('OTP:BAD') ||
        line == 'OTP:EXPIRED' ||
        line == 'OTP:LOCKED' ||
        line == 'OTP:MAXFAIL';
  }

  Future<String> _sendAndWait(String cmd, {int timeoutSec = 5}) async {
    if (!isConnected) return 'DISCONNECTED';
    final clean = cmd.replaceAll(RegExp(r'[\r\n]'), '').trim();
    if (clean.isEmpty) return 'ERROR';
    _complete('SUPERSEDED');
    final completer = Completer<String>();
    _pending = completer;
    try {
      final payload = utf8.encode('$clean\n');
      final useWithoutResp = !_cmdChar!.properties.write &&
          _cmdChar!.properties.writeWithoutResponse;
      await _cmdChar!.write(payload, withoutResponse: useWithoutResp);
      return await completer.future.timeout(
        Duration(seconds: timeoutSec),
        onTimeout: () => 'NO_RESPONSE',
      );
    } catch (_) {
      return 'ERROR';
    }
  }

  Future<String> startAndRequestOtp(String targetName, String password) async {
    _lastTarget = targetName.trim();
    _lastPassword = password.replaceAll(RegExp(r'[\r\n]'), '').trim();
    if (_lastTarget.isEmpty || _lastPassword.isEmpty) return 'ERROR';

    await _disconnectOnly();
    _closed = false;
    _cancelled = false;

    final target = _lastTarget.toLowerCase();

    try {
      if (!await FlutterBluePlus.isSupported) return 'ERROR';
      if (_cancelled) return 'CANCELLED';

      final adapter = await FlutterBluePlus.adapterState
          .where((s) => s != BluetoothAdapterState.unknown)
          .first
          .timeout(const Duration(seconds: 5));
      if (_cancelled) return 'CANCELLED';
      if (adapter != BluetoothAdapterState.on) return 'BT_OFF';

      final found = Completer<BluetoothDevice?>();
      _scanCompleter = found;
      String? scanErr;

      await _scanSub?.cancel();
      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        for (final r in results) {
          if (BleLink.nameOf(r) == target && !found.isCompleted) {
            found.complete(r.device);
          }
        }
      });

      FlutterBluePlus.startScan(timeout: const Duration(seconds: 9))
          .catchError((Object e) {
        scanErr = e.toString().toLowerCase();
        if (!found.isCompleted) found.complete(null);
      });

      _dev = await found.future
          .timeout(const Duration(seconds: 10), onTimeout: () => null);
      _scanCompleter = null;
      await _scanSub?.cancel();
      _scanSub = null;
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}

      if (_cancelled) return 'CANCELLED';
      if (_dev == null) {
        if (scanErr != null && scanErr!.contains('permission')) {
          return 'NO_PERM';
        }
        return 'NOT_FOUND';
      }

      await _dev!.connect(timeout: const Duration(seconds: 12));
      if (_cancelled) {
        await _disconnectOnly();
        return 'CANCELLED';
      }

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await _dev!.requestMtu(185);
        } catch (_) {}
      }

      _connSub = _dev!.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) {
          _connected = false;
          _cmdChar = null;
          _complete('DISCONNECTED');
        }
      });

      final services = await _dev!.discoverServices();
      if (_cancelled) {
        await _disconnectOnly();
        return 'CANCELLED';
      }

      BluetoothCharacteristic? statusChar;
      BluetoothCharacteristic? cmdChar;
      for (final s in services) {
        if (s.uuid == BleLink.serviceUuid) {
          for (final c in s.characteristics) {
            if (c.uuid == BleLink.statusUuid) statusChar = c;
            if (c.uuid == BleLink.commandUuid) cmdChar = c;
          }
        }
      }

      if (statusChar == null || cmdChar == null) {
        await _disconnectOnly();
        return 'ERROR';
      }

      _cmdChar = cmdChar;
      _rxBuf = '';
      await statusChar.setNotifyValue(true);
      _valSub = statusChar.onValueReceived.listen(_onBytes);
      _connected = true;

      final pairRes = await _sendAndWait('PAIR:$_lastPassword', timeoutSec: 5);
      if (_cancelled) {
        await _disconnectOnly();
        return 'CANCELLED';
      }
      if (pairRes != 'PAIR:OK') {
        await _disconnectOnly();
        return pairRes;
      }

      await Future.delayed(const Duration(milliseconds: 120));
      if (_cancelled) {
        await _disconnectOnly();
        return 'CANCELLED';
      }

      final otpRes = await _sendAndWait('OTP:REQ', timeoutSec: 5);
      if (otpRes != 'OTP:SENT') {
        await _disconnectOnly();
      }
      return otpRes;
    } catch (e) {
      await _disconnectOnly();
      if (_cancelled) return 'CANCELLED';
      final msg = e.toString().toLowerCase();
      if (msg.contains('permission')) return 'NO_PERM';
      return 'ERROR';
    } finally {
      await _scanSub?.cancel();
      _scanSub = null;
    }
  }

  Future<String> resendOtp() async {
    if (_cancelled) return 'CANCELLED';
    if (!isConnected) {
      return startAndRequestOtp(_lastTarget, _lastPassword);
    }
    final res = await _sendAndWait('OTP:REQ', timeoutSec: 5);
    if (res == 'ERR:UNPAIRED' || res == 'DISCONNECTED') {
      return startAndRequestOtp(_lastTarget, _lastPassword);
    }
    return res;
  }

  Future<String> verifyOtp(String otp) async {
    if (_cancelled) return 'CANCELLED';
    final code = otp.replaceAll(RegExp(r'[^0-9]'), '');
    if (code.length != 6) return 'OTP:BAD';
    if (!isConnected) {
      final recon = await _reconnectAndPairOnly();
      if (recon != 'PAIR:OK') return recon;
    }
    return _sendAndWait('OTP:VER:$code', timeoutSec: 5);
  }

  Future<String> _reconnectAndPairOnly() async {
    if (_lastTarget.isEmpty || _lastPassword.isEmpty) return 'DISCONNECTED';
    await _disconnectOnly();
    if (_cancelled) return 'CANCELLED';
    final target = _lastTarget.toLowerCase();
    try {
      final found = Completer<BluetoothDevice?>();
      _scanCompleter = found;
      await _scanSub?.cancel();
      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        for (final r in results) {
          if (BleLink.nameOf(r) == target && !found.isCompleted) {
            found.complete(r.device);
          }
        }
      });
      FlutterBluePlus.startScan(timeout: const Duration(seconds: 7))
          .catchError((_) {
        if (!found.isCompleted) found.complete(null);
      });
      _dev = await found.future
          .timeout(const Duration(seconds: 8), onTimeout: () => null);
      _scanCompleter = null;
      await _scanSub?.cancel();
      _scanSub = null;
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
      if (_cancelled) return 'CANCELLED';
      if (_dev == null) return 'NOT_FOUND';

      await _dev!.connect(timeout: const Duration(seconds: 10));
      if (_cancelled) {
        await _disconnectOnly();
        return 'CANCELLED';
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await _dev!.requestMtu(185);
        } catch (_) {}
      }
      final services = await _dev!.discoverServices();
      BluetoothCharacteristic? statusChar;
      BluetoothCharacteristic? cmdChar;
      for (final s in services) {
        if (s.uuid == BleLink.serviceUuid) {
          for (final c in s.characteristics) {
            if (c.uuid == BleLink.statusUuid) statusChar = c;
            if (c.uuid == BleLink.commandUuid) cmdChar = c;
          }
        }
      }
      if (statusChar == null || cmdChar == null) return 'ERROR';
      _cmdChar = cmdChar;
      _rxBuf = '';
      await statusChar.setNotifyValue(true);
      _valSub = statusChar.onValueReceived.listen(_onBytes);
      _connected = true;
      return await _sendAndWait('PAIR:$_lastPassword', timeoutSec: 4);
    } catch (_) {
      return 'ERROR';
    } finally {
      await _scanSub?.cancel();
      _scanSub = null;
    }
  }

  Future<void> _disconnectOnly() async {
    _connected = false;
    _cmdChar = null;
    await _valSub?.cancel();
    _valSub = null;
    await _connSub?.cancel();
    _connSub = null;
    try {
      await _dev?.disconnect();
    } catch (_) {}
    _dev = null;
  }

  Future<void> cancelAndClose({bool sendCancel = true}) async {
    if (_closed) return;
    _closed = true;
    _cancelled = true;
    if (_scanCompleter != null && !_scanCompleter!.isCompleted) {
      _scanCompleter!.complete(null);
    }
    _complete('CANCELLED');
    await _scanSub?.cancel();
    _scanSub = null;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    if (sendCancel && _connected && _cmdChar != null) {
      try {
        final payload = utf8.encode('OTP:CANCEL\n');
        final useWithoutResp = !_cmdChar!.properties.write &&
            _cmdChar!.properties.writeWithoutResponse;
        await _cmdChar!.write(payload, withoutResponse: useWithoutResp);
        await Future.delayed(const Duration(milliseconds: 80));
      } catch (_) {}
    }
    await _disconnectOnly();
  }
}
