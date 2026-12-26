import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: _isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor:
          _isDark ? ZynvoPalette.dark.bg : ZynvoPalette.light.bg,
      systemNavigationBarIconBrightness:
          _isDark ? Brightness.light : Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: MaterialApp(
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
  Timer? _otaTimer;
  bool _startupOtaChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ble.addListener(_onBleUpdate);
    _otaTimer = Timer(const Duration(seconds: 3), _checkStartupOta);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _toastTimer?.cancel();
    _otaTimer?.cancel();
    _ble.removeListener(_onBleUpdate);
    _ble.dispose();
    super.dispose();
  }

  Future<void> _checkStartupOta() async {
    if (_startupOtaChecked || !mounted) return;
    _startupOtaChecked = true;
    try {
      final info = await _ble.checkForOtaUpdate();
      if (!mounted || !info.updateAvailable) return;
      final p = ZynvoPalette.of(context);
      await showDialog<void>(
        context: context,
        barrierDismissible: !info.force,
        builder: (ctx) => PopScope(
          canPop: !info.force,
          child: AlertDialog(
            backgroundColor: p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: info.force ? p.danger : p.borderStrong,
              ),
            ),
            title: Text(
              info.force ? 'Update Required' : 'Update Available',
              style: p.displayStyle(size: 16, weight: FontWeight.w600),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ZYNVO v${info.latestVersion} is available (installed v${info.currentVersion}).',
                  style: p.bodyStyle(size: 13, color: p.textSec),
                ),
                if (info.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    info.notes,
                    style: p.bodyStyle(size: 12, color: p.muted),
                  ),
                ],
              ],
            ),
            actions: [
              if (!info.force)
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text('Later', style: p.bodyStyle(color: p.muted)),
                ),
              TextButton(
                onPressed: () {
                  if (!info.force) Navigator.of(ctx).pop();
                  _selectTab(3);
                },
                child: Text(
                  'Open Updates',
                  style: p.bodyStyle(color: p.accent, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (_) {
      // Silent startup check ignores offline / transient network failures.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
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
    if (_tabIndex == 1 && nextIdx != 1) {
      _ble.lockSettings(silent: true);
    }
    setState(() => _tabIndex = nextIdx);
  }

  void _openControllersManager({bool startAdding = false}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ControllersManagerSheet(
        ble: _ble,
        initialAddMode: startAdding,
      ),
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
                  padding: const EdgeInsets.fromLTRB(12, 10, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _openControllersManager(),
                          child: Row(
                            children: [
                              Icon(
                                Icons.chevron_left_rounded,
                                size: 22,
                                color: p.muted,
                              ),
                              const SizedBox(width: 2),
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

                      // Quick Add Controller Button
                      _HeaderIconButton(
                        icon: Icons.add_rounded,
                        iconColor: p.accent,
                        onTap: () => _openControllersManager(startAdding: true),
                      ),
                      const SizedBox(width: 8),
                      // BLE Units Button
                      _HeaderIconButton(
                        icon: t.connected
                            ? Icons.bluetooth_connected_rounded
                            : Icons.bluetooth_rounded,
                        iconColor: t.connected ? p.info : p.textSec,
                        onTap: () => _openControllersManager(),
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
                bottom: MediaQuery.of(context).padding.bottom + 86,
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

/// Multi-Controller Manager Sheet: Saved Controllers + Add Controller Scanner + Rename/Delete
class _ControllersManagerSheet extends StatefulWidget {
  final BleControllerService ble;
  final bool initialAddMode;

  const _ControllersManagerSheet({
    required this.ble,
    this.initialAddMode = false,
  });

  @override
  State<_ControllersManagerSheet> createState() =>
      _ControllersManagerSheetState();
}

class _ControllersManagerSheetState extends State<_ControllersManagerSheet> {
  late bool _addingNew;

  @override
  void initState() {
    super.initState();
    _addingNew = widget.initialAddMode || widget.ble.savedControllers.isEmpty;
    if (_addingNew) {
      widget.ble.startScan();
    }
  }

  Future<String?> _promptControllerName(String initialName, String title) async {
    return showDialog<String>(
      context: context,
      builder: (_) => _NamePromptDialog(
        initialName: initialName,
        title: title,
      ),
    );
  }

  Future<void> _confirmDelete(SavedController unit) async {
    final p = ZynvoPalette.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.borderStrong),
        ),
        title: Text(
          'Remove Controller',
          style: p.displayStyle(size: 16, weight: FontWeight.w600),
        ),
        content: Text(
          'Remove "${unit.customName}" from saved controllers?',
          style: p.bodyStyle(size: 13, color: p.textSec),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: p.bodyStyle(color: p.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Remove',
              style: p.bodyStyle(color: p.danger, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.ble.removeSavedController(unit.deviceId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);

    return AnimatedBuilder(
      animation: widget.ble,
      builder: (context, _) {
        final saved = widget.ble.savedControllers;
        final t = widget.ble.telemetry;

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.78,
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

              // Sheet Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      if (_addingNew && saved.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            widget.ble.stopScan();
                            setState(() => _addingNew = false);
                          },
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 16,
                              color: p.textSec,
                            ),
                          ),
                        ),
                      Text(
                        _addingNew ? 'Add Controller' : 'Controllers',
                        style: p.displayStyle(size: 17, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                  if (_addingNew)
                    GestureDetector(
                      onTap: widget.ble.isScanning
                          ? widget.ble.stopScan
                          : widget.ble.startScan,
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
                            if (widget.ble.isScanning)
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
                              widget.ble.isScanning ? 'Scanning' : 'Scan',
                              style: p.bodyStyle(size: 12, weight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    GestureDetector(
                      onTap: () {
                        setState(() => _addingNew = true);
                        widget.ble.startScan();
                      },
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: p.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_rounded, size: 16, color: p.onAccent),
                            const SizedBox(width: 4),
                            Text(
                              'Add Controller',
                              style: p.bodyStyle(
                                size: 12,
                                weight: FontWeight.w600,
                                color: p.onAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 14),

              // Body: Either Saved Controllers List OR Add Controller BLE Scanner
              if (!_addingNew)
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: saved.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 9),
                    itemBuilder: (context, idx) {
                      final unit = saved[idx];
                      final isConnected = t.connected &&
                          widget.ble.connectedDeviceId == unit.deviceId;
                      return GestureDetector(
                        onTap: widget.ble.isConnecting
                            ? null
                            : () async {
                                if (isConnected) {
                                  if (context.mounted) Navigator.of(context).pop();
                                  return;
                                }
                                final ok =
                                    await widget.ble.connectToSavedController(unit);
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
                            color: isConnected ? p.ok.withAlpha(22) : p.wellBg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isConnected ? p.ok.withAlpha(110) : p.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isConnected
                                      ? p.ok.withAlpha(32)
                                      : p.surface,
                                  border: Border.all(
                                    color: isConnected ? p.ok : p.border,
                                  ),
                                ),
                                child: Icon(
                                  isConnected
                                      ? Icons.bluetooth_connected_rounded
                                      : Icons.memory_rounded,
                                  size: 17,
                                  color: isConnected ? p.ok : p.accent,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      unit.customName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: p.bodyStyle(
                                        size: 13.5,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      isConnected
                                          ? 'Connected'
                                          : unit.bleName,
                                      style: p.monoStyle(
                                        size: 10.5,
                                        color: isConnected ? p.ok : p.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isConnected)
                                GestureDetector(
                                  onTap: () => widget.ble.disconnect(),
                                  child: Container(
                                    margin: const EdgeInsets.only(right: 6),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.danger.withAlpha(26),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      'Disconnect',
                                      style: p.bodyStyle(
                                        size: 11,
                                        weight: FontWeight.w600,
                                        color: p.danger,
                                      ),
                                    ),
                                  ),
                                ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 17,
                                  color: p.textSec,
                                ),
                                onPressed: () async {
                                  final nextName = await _promptControllerName(
                                    unit.customName,
                                    'Rename Controller',
                                  );
                                  if (nextName != null && nextName.isNotEmpty) {
                                    await widget.ble.renameSavedController(
                                      unit.deviceId,
                                      nextName,
                                    );
                                  }
                                },
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: p.muted,
                                ),
                                onPressed: () => _confirmDelete(unit),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                )
              else
                Flexible(
                  child: widget.ble.scanResults.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 30),
                          child: Text(
                            widget.ble.isScanning
                                ? 'Searching nearby units...'
                                : 'No devices found',
                            style: p.bodyStyle(size: 12.5, color: p.muted),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: widget.ble.scanResults.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final r = widget.ble.scanResults[idx];
                            final bleName =
                                r.device.platformName.trim().isNotEmpty
                                    ? r.device.platformName.trim()
                                    : r.advertisementData.advName.trim();
                            final label =
                                bleName.isNotEmpty ? bleName : 'ZYNVO-DG';

                            return GestureDetector(
                              onTap: widget.ble.isConnecting
                                  ? null
                                  : () async {
                                      await widget.ble.stopScan();
                                      if (!mounted) return;
                                      final chosenName =
                                          await _promptControllerName(
                                        label,
                                        'Add Controller',
                                      );
                                      if (chosenName == null) return;
                                      final ok = await widget.ble.connectToDevice(
                                        r.device,
                                        customName: chosenName.isNotEmpty
                                            ? chosenName
                                            : label,
                                        fallbackBleName: label,
                                      );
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
                                    Icon(
                                      Icons.add_circle_outline_rounded,
                                      size: 20,
                                      color: p.accent,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            label,
                                            style: p.bodyStyle(
                                              size: 13,
                                              weight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            r.device.remoteId.str,
                                            style: p.monoStyle(
                                              size: 10.5,
                                              color: p.muted,
                                            ),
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

class _NamePromptDialog extends StatefulWidget {
  final String initialName;
  final String title;

  const _NamePromptDialog({
    required this.initialName,
    required this.title,
  });

  @override
  State<_NamePromptDialog> createState() => _NamePromptDialogState();
}

class _NamePromptDialogState extends State<_NamePromptDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    return AlertDialog(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.borderStrong),
      ),
      title: Text(
        widget.title,
        style: p.displayStyle(size: 16, weight: FontWeight.w600),
      ),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        style: p.bodyStyle(size: 14),
        decoration: InputDecoration(
          hintText: 'Controller Name',
          hintStyle: p.bodyStyle(size: 13, color: p.muted),
          filled: true,
          fillColor: p.wellBg,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: p.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: p.accent),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text('Cancel', style: p.bodyStyle(color: p.muted)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: Text(
            'Save',
            style: p.bodyStyle(color: p.accent, weight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
