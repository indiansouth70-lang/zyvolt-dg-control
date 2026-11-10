import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// Reads the status line from one ESP32 controller over BLE.
/// READ ONLY: this class never writes anything to the controller.
class BleLink extends ChangeNotifier {
  static final Guid serviceUuid = Guid('4fafc201-1fb5-459e-8fcc-c5c9c331914b');
  static final Guid statusUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a8');

  final String deviceName;

  BleLink(this.deviceName);

  String status = 'Not connected';
  String lastLine = '-';
  int updates = 0;
  bool busy = false;
  bool connected = false;

  bool _disposed = false;
  BluetoothDevice? _device;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<List<int>>? _valueSub;

  void _update(VoidCallback fn) {
    if (_disposed) return;
    fn();
    notifyListeners();
  }

  String _nameOf(ScanResult r) {
    final adv = r.advertisementData.advName;
    return (adv.isNotEmpty ? adv : r.device.platformName).trim().toLowerCase();
  }

  void _onValue(List<int> bytes) {
    final text = utf8.decode(bytes, allowMalformed: true);
    _update(() {
      lastLine = text;
      updates++;
    });
  }

  Future<void> connect() async {
    if (busy || connected) return;
    final target = deviceName.trim().toLowerCase();
    _update(() {
      busy = true;
      status = 'Checking Bluetooth...';
      lastLine = '-';
      updates = 0;
    });

    try {
      if (!await FlutterBluePlus.isSupported) {
        _update(() => status = 'Bluetooth LE is not supported on this phone');
        return;
      }

      final adapter = await FlutterBluePlus.adapterState
          .where((s) => s != BluetoothAdapterState.unknown)
          .first
          .timeout(const Duration(seconds: 5));
      if (adapter != BluetoothAdapterState.on) {
        _update(() => status = 'Bluetooth is OFF. Turn it on and try again');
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
        _update(() => status = scanError != null
            ? 'Scan failed: $scanError'
            : '$deviceName not found. Is the controller powered on?');
        return;
      }

      _device = dev;
      _update(() => status = 'Connecting...');

      _connSub = dev.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) {
          _valueSub?.cancel();
          _valueSub = null;
          _update(() {
            connected = false;
            status = 'Disconnected';
          });
        }
      });

      await dev.connect(timeout: const Duration(seconds: 15));
      _update(() => status = 'Connected. Looking for status data...');

      final services = await dev.discoverServices();
      BluetoothCharacteristic? statusChar;
      for (final s in services) {
        if (s.uuid == serviceUuid) {
          for (final c in s.characteristics) {
            if (c.uuid == statusUuid) statusChar = c;
          }
        }
      }

      if (statusChar == null) {
        _update(() {
          connected = true;
          status = 'Connected, but the status data channel was not found';
        });
        return;
      }

      final first = await statusChar.read();
      _onValue(first);

      await statusChar.setNotifyValue(true);
      _valueSub = statusChar.onValueReceived.listen(_onValue);

      _update(() {
        connected = true;
        status = 'Connected. Reading live data';
      });
    } catch (e) {
      _update(() {
        connected = false;
        status = 'Error: $e';
      });
    } finally {
      _update(() => busy = false);
    }
  }

  Future<void> disconnect() async {
    await _valueSub?.cancel();
    _valueSub = null;
    try {
      await _device?.disconnect();
    } catch (_) {}
    _update(() {
      connected = false;
      status = 'Disconnected';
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
