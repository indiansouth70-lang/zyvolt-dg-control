import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class BleLink extends ChangeNotifier {
  static final Guid serviceUuid = Guid('4fafc201-1fb5-459e-8fcc-c5c9c331914b');
  static final Guid statusUuid  = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a8');
  static final Guid commandUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a9');

  final String deviceName;

  BleLink(this.deviceName);

  String status = 'Not connected';
  String lastLine = '-';
  int updates = 0;
  bool busy = false;
  bool connected = false;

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

  bool _disposed = false;
  BluetoothDevice? _device;
  BluetoothCharacteristic? _commandChar;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<List<int>>? _valueSub;
  String _rxBuf = '';

  void _update(VoidCallback fn) {
    if (_disposed) return;
    fn();
    notifyListeners();
  }

  String _nameOf(ScanResult r) {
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

      if (trimmed.startsWith('SETDATA:')) {
        _parseSettingsPacket(trimmed.substring(8));
        return;
      }

      updates++;

      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        try {
          final Map<String, dynamic> data =
              jsonDecode(trimmed) as Map<String, dynamic>;
          if (data['m'] is String) mode = (data['m'] as String).toUpperCase();
          if (data['e'] is String) engineState = (data['e'] as String).toUpperCase();
          if (data['l'] is String) loadSource = (data['l'] as String).toUpperCase();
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
    if (!chunk.contains('\n') && chunk.trim().startsWith('{') && chunk.trim().endsWith('}')) {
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
    final target = deviceName.trim().toLowerCase();
    _update(() {
      busy = true;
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
        _update(() => status = 'Turn ON Bluetooth and try again');
        return;
      }

      _update(() => status = 'Searching for $deviceName...');

      final found = Completer<BluetoothDevice?>();
      String? scanError;

      _scanSub = FlutterBluePlus.scanResults.listen((results) {
        for (final r in results) {
          if (_nameOf(r) == target && !found.isCompleted) {
            found.complete(r.device);
          }
        }
      });

      FlutterBluePlus.startScan(timeout: const Duration(seconds: 10))
          .catchError((Object e) {
        scanError = e.toString();
        if (!found.isCompleted) found.complete(null);
      });

      final dev = await found.future
          .timeout(const Duration(seconds: 12), onTimeout: () => null);

      await _scanSub?.cancel();
      _scanSub = null;
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}

      if (dev == null) {
        _update(() {
          if (scanError != null) {
            status = scanError!.toLowerCase().contains('permission')
                ? 'Allow Nearby Devices permission in Settings'
                : 'Unable to scan for $deviceName';
          } else {
            status = '$deviceName not found. Check controller power.';
          }
        });
        return;
      }

      _device = dev;
      _update(() => status = 'Connecting...');

      _connSub = dev.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) {
          _valueSub?.cancel();
          _valueSub = null;
          _commandChar = null;
          _update(() {
            connected = false;
            status = 'Disconnected';
            systemText = 'OFFLINE';
          });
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

      if (statusChar == null) {
        _update(() {
          connected = true;
          status = 'Connected (Limited status)';
        });
        return;
      }

      final first = await statusChar.read();
      if (first.isNotEmpty) {
        _onValue(first);
      }

      await statusChar.setNotifyValue(true);
      _valueSub = statusChar.onValueReceived.listen(_onValue);

      _update(() {
        connected = true;
        status = _commandChar != null ? 'Connected' : 'Connected (Read-Only)';
      });

      if (_commandChar != null) {
        await sendCommand('SYS:STATUS');
        await Future.delayed(const Duration(milliseconds: 140));
        await sendCommand('SET:GET');
      }
    } catch (e) {
      _update(() {
        connected = false;
        _commandChar = null;
        status = _friendlyError(e);
      });
    } finally {
      _update(() => busy = false);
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
    await _valueSub?.cancel();
    _valueSub = null;
    _commandChar = null;
    try {
      await _device?.disconnect();
    } catch (_) {}
    _update(() {
      connected = false;
      status = 'Disconnected';
      systemText = 'OFFLINE';
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _scanSub?.cancel();
    _connSub?.cancel();
    _valueSub?.cancel();
    try {
      _device?.disconnect();
    } catch (_) {}
    super.dispose();
  }
}
