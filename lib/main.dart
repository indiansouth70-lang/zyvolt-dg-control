import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/controller_models.dart';
import 'screens/control_screen.dart';
import 'screens/faults_about_screens.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'services/ble_controller_service.dart';
import 'theme/zynvo_theme.dart';
import 'widgets/zynvo_brand_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  runApp(const ZynvoApp());
}

class ZynvoApp extends StatefulWidget {
  const ZynvoApp({super.key});

  @override
  State<ZynvoApp> createState() => _ZynvoAppState();
}

class _ZynvoAppState extends State<ZynvoApp> {
  static const String _prefDark = 'zynvo_dark_mode';

  bool _isDark = true;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isDark = prefs.getBool(_prefDark) ?? true;
    });
  }

  Future<void> _toggleTheme() async {
    final next = !_isDark;
    setState(() => _isDark = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDark, next);
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: _isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor:
            _isDark ? ZynvoPalette.dark.bg : ZynvoPalette.light.bg,
        systemNavigationBarIconBrightness:
            _isDark ? Brightness.light : Brightness.dark,
      ),
    );

    return MaterialApp(
      title: 'ZYNVO',
      debugShowCheckedModeBanner: false,
      theme: ZynvoTheme.build(false),
      darkTheme: ZynvoTheme.build(true),
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 380),
        child: _showSplash
            ? SplashScreen(
                key: const ValueKey('splash'),
                onComplete: () => setState(() => _showSplash = false),
              )
            : ZynvoShell(
                key: const ValueKey('shell'),
                isDark: _isDark,
                onToggleTheme: _toggleTheme,
              ),
      ),
    );
  }
}

class ZynvoShell extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;

  const ZynvoShell({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
  });

  @override
  State<ZynvoShell> createState() => _ZynvoShellState();
}

class _ZynvoShellState extends State<ZynvoShell> with WidgetsBindingObserver {
  final BleControllerService _ble = BleControllerService();

  int _tabIndex = 0;
  int _lastToastNonce = 0;
  String? _visibleToast;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ble.addListener(_onBleUpdate);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _toastTimer?.cancel();
    _ble.removeListener(_onBleUpdate);
    _ble.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Auto-lock Settings if app goes to background
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _ble.lockSettings(silent: true);
    }
  }

  void _onBleUpdate() {
    if (!mounted) return;
    if (_ble.toastNonce != _lastToastNonce && _ble.toastMessage != null) {
      _lastToastNonce = _ble.toastNonce;
      _showToast(_ble.toastMessage!);
    }
    setState(() {});
  }

  void _showToast(String message) {
    _toastTimer?.cancel();
    setState(() => _visibleToast = message);
    _toastTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _visibleToast = null);
    });
  }

  void _selectTab(int nextIdx) {
    if (nextIdx == _tabIndex) return;
    // Instant auto-lock whenever leaving Settings tab
    if (_tabIndex == 1 && nextIdx != 1) {
      _ble.lockSettings(silent: true);
    }
    setState(() => _tabIndex = nextIdx);
  }

  void _openBleScannerSheet() {
    _ble.startScan();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _BleScannerSheet(ble: _ble),
    ).whenComplete(() => _ble.stopScan());
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final t = _ble.telemetry;

    final Widget body = switch (_tabIndex) {
      0 => ControlScreen(
          ble: _ble,
          onOpenFaults: () => _selectTab(2),
        ),
      1 => SettingsScreen(ble: _ble),
      2 => FaultsScreen(ble: _ble),
      _ => AboutScreen(ble: _ble),
    };

    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                // Top Hardware Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _openBleScannerSheet,
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: p.isDark
                                      ? const Color(0xFF10131A)
                                      : const Color(0xFF121316),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: p.borderStrong),
                                ),
                                child: Center(
                                  child: ZynvoLogoMark(
                                    size: 19,
                                    primary: const Color(0xFFF8FAFC),
                                    accent: p.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.deviceName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: p.displayStyle(
                                        size: 14,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Row(
                                      children: [
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: t.connected ? p.ok : p.muted,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          t.connected
                                              ? 'BLE Linked'
                                              : _ble.isConnecting
                                                  ? 'Connecting...'
                                                  : 'Offline',
                                          style: p.monoStyle(
                                            size: 10.5,
                                            weight: FontWeight.w500,
                                            color: t.connected ? p.ok : p.muted,
                                          ),
                                        ),
                                        if (t.connected) ...[
                                          const SizedBox(width: 8),
                                          _SignalBars(rssi: t.rssi, color: p.ok),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // BLE Button
                      _HeaderIconButton(
                        icon: t.connected
                            ? Icons.bluetooth_connected_rounded
                            : Icons.bluetooth_rounded,
                        iconColor: t.connected ? p.info : p.textSec,
                        onTap: _openBleScannerSheet,
                      ),
                      const SizedBox(width: 8),
                      // Dark/Light Theme Toggle
                      _HeaderIconButton(
                        icon: widget.isDark
                            ? Icons.wb_sunny_outlined
                            : Icons.nightlight_outlined,
                        iconColor: p.textSec,
                        onTap: widget.onToggleTheme,
                      ),
                    ],
                  ),
                ),

                Expanded(child: body),
              ],
            ),

            // Floating Transient Toast Pill
            if (_visibleToast != null)
              Positioned(
                top: 66,
                left: 24,
                right: 24,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: p.isDark
                            ? const Color(0xFF1F2430)
                            : const Color(0xFF121316),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white.withAlpha(28)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(90),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Text(
                        _visibleToast!,
                        style: p.bodyStyle(
                          size: 12,
                          weight: FontWeight.w500,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // Floating Obsidian 4-Tab Dock
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.of(context).padding.bottom + 12,
              child: Container(
                height: 62,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: p.isDark
                      ? const Color(0xF012151D)
                      : const Color(0xF2FFFFFF),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.borderStrong),
                  boxShadow: [
                    BoxShadow(
                      color: p.isDark
                          ? Colors.black.withAlpha(155)
                          : const Color(0xFF0F172A).withAlpha(32),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    _DockTabItem(
                      icon: Icons.bolt_rounded,
                      label: 'Control',
                      active: _tabIndex == 0,
                      onTap: () => _selectTab(0),
                    ),
                    _DockTabItem(
                      icon: Icons.tune_rounded,
                      label: 'Settings',
                      active: _tabIndex == 1,
                      onTap: () => _selectTab(1),
                    ),
                    _DockTabItem(
                      icon: Icons.warning_amber_rounded,
                      label: 'Faults',
                      active: _tabIndex == 2,
                      alertDot: t.faultCode != 0,
                      onTap: () => _selectTab(2),
                    ),
                    _DockTabItem(
                      icon: Icons.info_outline_rounded,
                      label: 'About',
                      active: _tabIndex == 3,
                      onTap: () => _selectTab(3),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  const _HeaderIconButton({
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.surface,
          border: Border.all(color: p.border),
        ),
        child: Icon(icon, size: 18, color: iconColor),
      ),
    );
  }
}

class _DockTabItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final bool alertDot;
  final VoidCallback onTap;

  const _DockTabItem({
    required this.icon,
    required this.label,
    required this.active,
    this.alertDot = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: active ? p.accent : p.muted,
                ),
                if (alertDot)
                  Positioned(
                    right: -3,
                    top: -2,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.danger,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: p.bodyStyle(
                size: 10.5,
                weight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? p.text : p.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignalBars extends StatelessWidget {
  final int rssi;
  final Color color;

  const _SignalBars({required this.rssi, required this.color});

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final level = rssi >= -60
        ? 4
        : rssi >= -72
            ? 3
            : rssi >= -85
                ? 2
                : 1;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(4, (idx) {
        final lit = idx < level;
        return Container(
          width: 2.5,
          height: 4.5 + idx * 2.2,
          margin: const EdgeInsets.only(right: 1.5),
          decoration: BoxDecoration(
            color: lit ? color : p.borderStrong,
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }
}

class _BleScannerSheet extends StatelessWidget {
  final BleControllerService ble;

  const _BleScannerSheet({required this.ble});

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);

    return AnimatedBuilder(
      animation: ble,
      builder: (context, _) {
        final t = ble.telemetry;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.72,
          ),
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            MediaQuery.of(context).padding.bottom + 18,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: p.borderStrong)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: p.borderStrong,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Controllers',
                    style: p.displayStyle(size: 17, weight: FontWeight.w600),
                  ),
                  GestureDetector(
                    onTap: ble.isScanning ? ble.stopScan : ble.startScan,
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: p.wellBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (ble.isScanning)
                            SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                                color: p.accent,
                              ),
                            )
                          else
                            Icon(Icons.refresh_rounded, size: 14, color: p.text),
                          const SizedBox(width: 6),
                          Text(
                            ble.isScanning ? 'Scanning' : 'Scan',
                            style: p.bodyStyle(size: 12, weight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              if (t.connected) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: p.ok.withAlpha(22),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: p.ok.withAlpha(100)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.bluetooth_connected_rounded, size: 18, color: p.ok),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          t.deviceName,
                          style: p.bodyStyle(size: 13.5, weight: FontWeight.w600),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => ble.disconnect(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: p.danger.withAlpha(26),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Disconnect',
                            style: p.bodyStyle(
                              size: 11.5,
                              weight: FontWeight.w600,
                              color: p.danger,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 12),

              Flexible(
                child: ble.scanResults.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          ble.isScanning ? 'Searching nearby units...' : 'No devices found',
                          style: p.bodyStyle(size: 12.5, color: p.muted),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: ble.scanResults.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final r = ble.scanResults[idx];
                          final name = r.device.platformName.trim().isNotEmpty
                              ? r.device.platformName.trim()
                              : r.advertisementData.advName.trim();
                          return GestureDetector(
                            onTap: ble.isConnecting
                                ? null
                                : () async {
                                    final ok = await ble.connectToDevice(r.device);
                                    if (ok && context.mounted) {
                                      Navigator.of(context).pop();
                                    }
                                  },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: p.wellBg,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: p.border),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.memory_rounded, size: 18, color: p.accent),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name.isNotEmpty ? name : 'BLE Unit',
                                          style: p.bodyStyle(
                                            size: 13,
                                            weight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          r.device.remoteId.str,
                                          style: p.monoStyle(size: 10.5, color: p.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _SignalBars(rssi: r.rssi, color: p.info),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
