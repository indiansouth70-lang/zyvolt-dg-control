import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/ble_controller_service.dart';
import '../theme/zynvo_theme.dart';
import '../utils/haptics.dart';
import '../widgets/zynvo_brand_widgets.dart';

/// Requests Nearby Devices & Bluetooth readiness right after app opening.
class PermissionSetupScreen extends StatefulWidget {
  final BleControllerService ble;
  final VoidCallback onReady;

  const PermissionSetupScreen({
    super.key,
    required this.ble,
    required this.onReady,
  });

  @override
  State<PermissionSetupScreen> createState() => _PermissionSetupScreenState();
}

class _PermissionSetupScreenState extends State<PermissionSetupScreen>
    with WidgetsBindingObserver {
  bool _checking = true;
  bool _nearbyGranted = false;
  bool _bluetoothOn = false;
  bool _permanentlyDenied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus({bool autoProceed = true}) async {
    setState(() => _checking = true);
    final permOk = await widget.ble.hasBlePermissions();
    final btOn = await widget.ble.isBluetoothOn();
    final scanPerm = await Permission.bluetoothScan.status;
    final connPerm = await Permission.bluetoothConnect.status;
    final locPerm = await Permission.locationWhenInUse.status;

    final deniedForever = !permOk &&
        (scanPerm.isPermanentlyDenied ||
            connPerm.isPermanentlyDenied ||
            locPerm.isPermanentlyDenied);

    if (!mounted) return;
    setState(() {
      _nearbyGranted = permOk;
      _bluetoothOn = btOn;
      _permanentlyDenied = deniedForever;
      _checking = false;
    });

    if (autoProceed && permOk && btOn) {
      widget.onReady();
    }
  }

  Future<void> _requestPermissions() async {
    ZynvoHaptics.heavy();
    if (_permanentlyDenied) {
      await openAppSettings();
      return;
    }
    final ok = await widget.ble.requestBlePermissions();
    if (!ok) {
      ZynvoHaptics.error();
    }
    await _refreshStatus(autoProceed: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final allReady = _nearbyGranted && _bluetoothOn;

    return Scaffold(
      backgroundColor: p.bg,
      body: ZynvoAmbientBackground(
        child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF121316),
                      borderRadius: BorderRadius.circular(ZynvoRadius.control),
                      border: Border.all(color: p.borderStrong),
                    ),
                    child: Center(
                      child: ZynvoLogoMark(
                        size: 22,
                        primary: const Color(0xFFF8FAFC),
                        accent: p.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Permissions',
                        style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w700),
                      ),
                      Text(
                        'Required to connect your DG controller',
                        style: p.bodyStyle(size: ZynvoType.xs, color: p.muted),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 28),

              ObsidianChassisCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _PermissionStatusRow(
                      icon: Icons.devices_other_rounded,
                      title: 'Nearby Devices',
                      subtitle: 'Scan & connect ZYNVO BLE controller',
                      granted: _nearbyGranted,
                      showTopBorder: false,
                    ),
                    _PermissionStatusRow(
                      icon: Icons.bluetooth_rounded,
                      title: 'Bluetooth',
                      subtitle: _bluetoothOn
                          ? 'Bluetooth is turned on'
                          : 'Turn on Bluetooth in phone settings',
                      granted: _bluetoothOn,
                      showTopBorder: true,
                    ),
                  ],
                ),
              ),

              const Spacer(),

              if (_checking)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: p.accent,
                      ),
                    ),
                  ),
                ),

              if (!allReady) ...[
                GestureDetector(
                  onTap: _nearbyGranted
                      ? () {
                          ZynvoHaptics.tap();
                          _refreshStatus(autoProceed: true);
                        }
                      : _requestPermissions,
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(ZynvoRadius.control),
                    ),
                    child: Center(
                      child: Text(
                        !_nearbyGranted
                            ? (_permanentlyDenied
                                ? 'Open App Settings'
                                : 'Allow Nearby Devices')
                            : 'Check Bluetooth Again',
                        style: p.bodyStyle(
                          size: ZynvoType.sm,
                          weight: FontWeight.w700,
                          color: p.onAccent,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (_nearbyGranted && !_bluetoothOn)
                  GestureDetector(
                    onTap: () {
                      ZynvoHaptics.tap();
                      openAppSettings();
                    },
                    child: Container(
                      height: 46,
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(ZynvoRadius.control),
                        border: Border.all(color: p.borderStrong),
                      ),
                      child: Center(
                        child: Text(
                          'Open Settings',
                          style: p.bodyStyle(
                            size: ZynvoType.sm,
                            weight: FontWeight.w600,
                            color: p.textSec,
                          ),
                        ),
                      ),
                    ),
                  ),
              ] else
                GestureDetector(
                  onTap: () {
                    ZynvoHaptics.heavy();
                    widget.onReady();
                  },
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: p.ok,
                      borderRadius: BorderRadius.circular(ZynvoRadius.control),
                    ),
                    child: Center(
                      child: Text(
                        'Continue',
                        style: p.bodyStyle(
                          size: ZynvoType.sm,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _PermissionStatusRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;
  final bool showTopBorder;

  const _PermissionStatusRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.showTopBorder,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final statusColor = granted ? p.ok : p.warning;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: showTopBorder ? Border(top: BorderSide(color: p.border)) : null,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: statusColor.withAlpha(24),
              border: Border.all(color: statusColor.withAlpha(90)),
            ),
            child: Icon(icon, size: 19, color: statusColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: p.bodyStyle(size: ZynvoType.sm, weight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: p.bodyStyle(size: ZynvoType.xs, color: p.muted),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withAlpha(24),
              borderRadius: BorderRadius.circular(ZynvoRadius.control),
            ),
            child: Text(
              granted ? 'Allowed' : 'Required',
              style: p.monoStyle(
                size: ZynvoType.xs,
                weight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
