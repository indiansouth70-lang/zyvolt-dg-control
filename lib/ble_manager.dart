import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

enum BleConnectionState {
  disconnected,
  scanning,
  connecting,
  connected,
}

class BleManager {
  static final BleManager _instance = BleManager._internal();
  factory BleManager() => _instance;
  BleManager._internal();

  final ValueNotifier<BluetoothAdapterState> adapterState =
      ValueNotifier<BluetoothAdapterState>(BluetoothAdapterState.unknown);

  final ValueNotifier<BleConnectionState> connectionState =
      ValueNotifier<BleConnectionState>(BleConnectionState.disconnected);

  final ValueNotifier<String> statusMessage =
      ValueNotifier<String>('Not connected');

  StreamSubscription<BluetoothAdapterState>? _adapterSubscription;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  BluetoothDevice? _connectedDevice;

  void init() {
    // Monitor Bluetooth adapter state (ON / OFF / UNAVAILABLE)
    _adapterSubscription = FlutterBluePlus.adapterState.listen((state) {
      adapterState.value = state;
      if (state != BluetoothAdapterState.on) {
        connectionState.value = BleConnectionState.disconnected;
        statusMessage.value = 'Bluetooth is turned OFF';
      }
    });
  }

  // Scan and connect matching the target controller name
  Future<void> connectToController(String targetName, {String? pairingCode}) async {
    if (adapterState.value != BluetoothAdapterState.on) {
      statusMessage.value = 'Please turn on Bluetooth';
      return;
    }

    connectionState.value = BleConnectionState.scanning;
    statusMessage.value = 'Searching for $targetName...';

    try {
      await FlutterBluePlus.stopScan();
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 8));

      _scanSubscription?.cancel();
      _scanSubscription = FlutterBluePlus.scanResults.listen((results) async {
        for (ScanResult r in results) {
          final advertisedName = r.advertisementData.advName;
          final deviceName = r.device.platformName;

          // Match by user-defined controller name or pairing code
          bool matches = false;
          if (targetName.isNotEmpty &&
              (advertisedName.toLowerCase() == targetName.toLowerCase() ||
               deviceName.toLowerCase() == targetName.toLowerCase())) {
            matches = true;
          }
          if (pairingCode != null && pairingCode.isNotEmpty &&
              advertisedName.contains(pairingCode)) {
            matches = true;
          }

          if (matches) {
            await FlutterBluePlus.stopScan();
            connectionState.value = BleConnectionState.connecting;
            statusMessage.value = 'Connecting to $targetName...';

            _connectedDevice = r.device;
            await _connectedDevice!.connect(
              license: License.free,
              timeout: const Duration(seconds: 5),
            );

            connectionState.value = BleConnectionState.connected;
            statusMessage.value = 'Connected to $targetName';
            break;
          }
        }
      });
    } catch (e) {
      connectionState.value = BleConnectionState.disconnected;
      statusMessage.value = 'Scan error: $e';
    }
  }

  Future<void> disconnect() async {
    try {
      await _scanSubscription?.cancel();
      await FlutterBluePlus.stopScan();
      if (_connectedDevice != null) {
        await _connectedDevice!.disconnect();
        _connectedDevice = null;
      }
    } catch (_) {}
    connectionState.value = BleConnectionState.disconnected;
    statusMessage.value = 'Disconnected';
  }

  void dispose() {
    _adapterSubscription?.cancel();
    _scanSubscription?.cancel();
  }
}
