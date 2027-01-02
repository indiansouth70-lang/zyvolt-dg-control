import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/controller_models.dart';
import 'screens/add_controller_screen.dart';
import 'screens/app_lock_screen.dart';
import 'screens/control_screen.dart';
import 'screens/faults_about_screens.dart';
import 'screens/permission_setup_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'services/app_lock_service.dart';
import 'services/ble_controller_service.dart';
import 'theme/zynvo_theme.dart';
import 'utils/haptics.dart';
import 'widgets/zynvo_brand_widgets.dart';

enum _AppStage { splash, permissions, addController, shell }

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

class _ZynvoAppState extends State<ZynvoApp> with WidgetsBindingObserver {
  static const String _prefDark = 'zynvo_dark_mode';

  final BleControllerService _ble = BleControllerService();
  final AppLockService _appLock = AppLockService();

  bool _isDark = true;
  bool _waitingForLoad = false;
  bool _privacyShield = false;
  _AppStage _stage = _AppStage.splash;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadTheme();
    _ble.addListener(_onBleChanged);
    _appLock.addListener(_onLockChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ble.removeListener(_onBleChanged);
    _appLock.removeListener(_onLockChanged);
    _ble.dispose();
    _appLock.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _appLock.lockIfEnabled();
      if (_privacyShield && mounted) {
        setState(() => _privacyShield = false);
      }
    } else if (state == AppLifecycleState.inactive) {
      if (_appLock.enabled && !_privacyShield && mounted) {
        setState(() => _privacyShield = true);
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_privacyShield && mounted) {
        setState(() => _privacyShield = false);
      }
    }
  }

  void _onLockChanged() {
    if (mounted) setState(() {});
  }

  void _onBleChanged() {
    if (!mounted) return;
    if (_waitingForLoad && _ble.hasLoadedSavedData) {
      _waitingForLoad = false;
      setState(() {
        _stage = _ble.savedControllers.isEmpty
            ? _AppStage.addController
            : _AppStage.shell;
      });
      return;
    }
    // If user removed the last saved controller, return to Add Controller flow.
    if (_stage == _AppStage.shell &&
        _ble.hasLoadedSavedData &&
        _ble.savedControllers.isEmpty) {
      setState(() => _stage = _AppStage.addController);
    }
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isDark = prefs.getBool(_prefDark) ?? true;
    });
  }

  Future<void> _toggleTheme() async {
    ZynvoHaptics.select();
    final next = !_isDark;
    setState(() => _isDark = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDark, next);
  }

  void _onSplashComplete() {
    if (!mounted) return;
    setState(() => _stage = _AppStage.permissions);
  }

  void _onPermissionsReady() {
    if (!mounted) return;
    if (!_ble.hasLoadedSavedData) {
      _waitingForLoad = true;
      return;
    }
    // Zero demo controllers: if none are saved yet, open Add Controller first.
    final nextStage = _ble.savedControllers.isEmpty
        ? _AppStage.addController
        : _AppStage.shell;
    setState(() => _stage = nextStage);
  }

  void _onControllerAdded() {
    if (!mounted) return;
    setState(() => _stage = _AppStage.shell);
  }

  @override
  Widget build(BuildContext context) {
    final isOpening = _stage == _AppStage.splash;
    final lockedOut =
        !isOpening && _appLock.enabled && (!_appLock.unlocked || _privacyShield);
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness:
          isOpening ? Brightness.dark : (_isDark ? Brightness.light : Brightness.dark),
      statusBarBrightness:
          isOpening ? Brightness.light : (_isDark ? Brightness.dark : Brightness.light),
      systemNavigationBarColor: isOpening
          ? const Color(0xFFFFFFFF)
          : (_isDark ? ZynvoPalette.dark.bg : ZynvoPalette.light.bg),
      systemNavigationBarIconBrightness:
          isOpening ? Brightness.dark : (_isDark ? Brightness.light : Brightness.dark),
    );

    final Widget screen = lockedOut
        ? AppLockScreen(
            key: const ValueKey('app_lock'),
            appLock: _appLock,
          )
        : switch (_stage) {
            _AppStage.splash => SplashScreen(
                key: const ValueKey('splash'),
                onComplete: _onSplashComplete,
              ),
            _AppStage.permissions => PermissionSetupScreen(
                key: const ValueKey('permissions'),
                ble: _ble,
                onReady: _onPermissionsReady,
              ),
            _AppStage.addController => AddControllerScreen(
                key: const ValueKey('add_controller'),
                ble: _ble,
                onConnected: _onControllerAdded,
              ),
            _AppStage.shell => ZynvoShell(
                key: const ValueKey('shell'),
                ble: _ble,
                appLock: _appLock,
                isDark: _isDark,
                onToggleTheme: _toggleTheme,
              ),
          };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: MaterialApp(
        title: 'ZYNVO',
        debugShowCheckedModeBanner: false,
        theme: ZynvoTheme.build(false),
        darkTheme: ZynvoTheme.build(true),
        themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
        home: AnimatedSwitcher(
          duration: const Duration(milliseconds: 340),
          child: screen,
        ),
      ),
    );
  }
}

class ZynvoShell extends StatefulWidget {
  final BleControllerService ble;
  final AppLockService appLock;
  final bool isDark;
  final VoidCallback onToggleTheme;

  const ZynvoShell({
    super.key,
    required this.ble,
    required this.appLock,
    required this.isDark,
    required this.onToggleTheme,
  });

  @override
  State<ZynvoShell> createState() => _ZynvoShellState();
}

class _ZynvoShellState extends State<ZynvoShell> with WidgetsBindingObserver {
  BleControllerService get _ble => widget.ble;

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
              borderRadius: BorderRadius.circular(ZynvoRadius.card),
              side: BorderSide(
                color: info.force ? p.danger : p.borderStrong,
              ),
            ),
            title: Text(
              info.force ? 'Update Required' : 'Update Available',
              style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ZYNVO v${info.latestVersion} is available (installed v${info.currentVersion}).',
                  style: p.bodyStyle(size: ZynvoType.sm, color: p.textSec),
                ),
                if (info.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    info.notes,
                    style: p.bodyStyle(size: ZynvoType.xs, color: p.muted),
                  ),
                ],
              ],
            ),
            actions: [
              if (!info.force)
                TextButton(
                  onPressed: () {
                    ZynvoHaptics.tap();
                    Navigator.of(ctx).pop();
                  },
                  child: Text('Later', style: p.bodyStyle(color: p.muted)),
                ),
              TextButton(
                onPressed: () {
                  ZynvoHaptics.heavy();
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

  Future<void> _selectTab(int nextIdx) async {
    if (nextIdx == _tabIndex) return;
    if (_tabIndex == 1 && _ble.hasUnsavedSettingsChanges) {
      final p = ZynvoPalette.of(context);
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ZynvoRadius.card),
            side: BorderSide(color: p.borderStrong),
          ),
          title: Text(
            'Unsaved Settings',
            style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
          ),
          content: Text(
            'You edited settings without saving to the controller. Discard changes and leave?',
            style: p.bodyStyle(size: ZynvoType.sm, color: p.textSec),
          ),
          actions: [
            TextButton(
              onPressed: () {
                ZynvoHaptics.tap();
                Navigator.of(ctx).pop(false);
              },
              child: Text('Stay', style: p.bodyStyle(color: p.muted)),
            ),
            TextButton(
              onPressed: () {
                ZynvoHaptics.heavy();
                Navigator.of(ctx).pop(true);
              },
              child: Text(
                'Discard & Leave',
                style: p.bodyStyle(color: p.danger, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
      if (discard != true) return;
      _ble.discardSettingsChanges(notify: false);
    }
    ZynvoHaptics.select();
    if (_tabIndex == 1 && nextIdx != 1) {
      _ble.lockSettings(silent: true);
    }
    setState(() => _tabIndex = nextIdx);
  }

  void _openAddControllerPage() {
    ZynvoHaptics.tap();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeCtx) => AddControllerScreen(
          ble: _ble,
          onConnected: () => Navigator.of(routeCtx).pop(),
          onCancel: () => Navigator.of(routeCtx).pop(),
        ),
      ),
    );
  }

  void _openControllersManager() {
    ZynvoHaptics.tap();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ControllersManagerSheet(
        ble: _ble,
        onAddNew: () {
          Navigator.of(ctx).pop();
          _openAddControllerPage();
        },
      ),
    );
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
      _ => AboutScreen(ble: _ble, appLock: widget.appLock),
    };

    final Color? ambientTint = t.faultCode != 0
        ? p.danger
        : t.engineState == EngineState.cranking
            ? p.warning
            : t.loadSource == LoadSource.dg
                ? p.ok
                : t.loadSource == LoadSource.mains
                    ? p.info
                    : null;

    return Scaffold(
      backgroundColor: p.bg,
      body: ZynvoAmbientBackground(
        tintColor: ambientTint,
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Column(
                children: [
                  // Top Hardware Header (8pt grid)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      ZynvoSpace.x1,
                      ZynvoSpace.x1,
                      ZynvoSpace.x2,
                      ZynvoSpace.x1,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _openControllersManager,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.chevron_left_rounded,
                                  size: 22,
                                  color: p.muted,
                                ),
                                const SizedBox(width: ZynvoSpace.micro),
                                Container(
                                  width: ZynvoSpace.x4,
                                  height: ZynvoSpace.x4,
                                  decoration: BoxDecoration(
                                    color: p.isDark
                                        ? const Color(0xFF10131A)
                                        : const Color(0xFF15191E),
                                    borderRadius: BorderRadius.circular(ZynvoRadius.control),
                                    border: Border.all(color: p.borderStrong),
                                  ),
                                  child: Center(
                                    child: ZynvoLogoMark(
                                      size: 18,
                                      primary: const Color(0xFFF8FAFC),
                                      accent: p.accent,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: ZynvoSpace.x1),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.deviceName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: p.displayStyle(
                                          size: ZynvoType.sm,
                                          weight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(2),
                                              color: t.connected ? p.ok : p.muted,
                                            ),
                                          ),
                                          const SizedBox(width: ZynvoSpace.micro),
                                          Text(
                                            t.connected
                                                ? 'BLE Linked'
                                                : _ble.isConnecting
                                                    ? 'Connecting...'
                                                    : 'Offline',
                                            style: p.monoStyle(
                                              size: ZynvoType.xs,
                                              weight: FontWeight.w500,
                                              color: t.connected ? p.ok : p.muted,
                                            ),
                                          ),
                                          if (t.connected) ...[
                                            const SizedBox(width: ZynvoSpace.x1),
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

                        // Quick Add Controller Button (Exact Name + Password)
                        _HeaderIconButton(
                          icon: Icons.add_rounded,
                          iconColor: p.accent,
                          onTap: _openAddControllerPage,
                        ),
                        const SizedBox(width: ZynvoSpace.x1),
                        // BLE Units Button
                        _HeaderIconButton(
                          icon: t.connected
                              ? Icons.bluetooth_connected_rounded
                              : Icons.bluetooth_rounded,
                          iconColor: t.connected ? p.info : p.textSec,
                          onTap: _openControllersManager,
                        ),
                        const SizedBox(width: ZynvoSpace.x1),
                        // Dark/Light Theme Toggle (preserved inside main app)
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

              // Floating Layered Glass Toast
              if (_visibleToast != null)
                Positioned(
                  bottom: MediaQuery.of(context).padding.bottom + 88,
                  left: ZynvoSpace.x3,
                  right: ZynvoSpace.x3,
                  child: IgnorePointer(
                    child: Center(
                      child: ZynvoGlassSurface(
                        blurSigma: 14,
                        borderRadius: ZynvoRadius.control,
                        tintColor: p.isDark
                            ? const Color(0xD9232A32)
                            : const Color(0xE0171B20),
                        borderColor: Colors.white.withAlpha(32),
                        padding: const EdgeInsets.symmetric(
                          horizontal: ZynvoSpace.x2,
                          vertical: ZynvoSpace.x1,
                        ),
                        child: Text(
                          _visibleToast!,
                          style: p.bodyStyle(
                            size: ZynvoType.xs,
                            weight: FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Floating Layered Glass 4-Tab Dock (64px = 8x8pt grid)
              Positioned(
                left: ZynvoSpace.x2,
                right: ZynvoSpace.x2,
                bottom: MediaQuery.of(context).padding.bottom + ZynvoSpace.x2,
                child: ZynvoGlassSurface(
                  blurSigma: 20,
                  borderRadius: ZynvoRadius.card,
                  tintColor: p.glassDock,
                  borderColor: p.borderStrong,
                  padding: const EdgeInsets.symmetric(horizontal: ZynvoSpace.x1),
                  child: SizedBox(
                    height: ZynvoSpace.x6 + ZynvoSpace.x2,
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
              ),
            ],
          ),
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
      onTap: () {
        ZynvoHaptics.tap();
        onTap();
      },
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
                size: ZynvoType.xs,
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

/// Multi-Controller Manager Sheet: Saved Verified Controllers + Add via exact credentials
class _ControllersManagerSheet extends StatelessWidget {
  final BleControllerService ble;
  final VoidCallback onAddNew;

  const _ControllersManagerSheet({
    required this.ble,
    required this.onAddNew,
  });

  Future<String?> _promptControllerName(
    BuildContext context,
    String initialName,
    String title,
  ) async {
    return showDialog<String>(
      context: context,
      builder: (_) => _NamePromptDialog(
        initialName: initialName,
        title: title,
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, SavedController unit) async {
    final p = ZynvoPalette.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ZynvoRadius.card),
          side: BorderSide(color: p.borderStrong),
        ),
        title: Text(
          'Remove Controller',
          style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
        ),
        content: Text(
          'Remove "${unit.customName}" and its saved password?',
          style: p.bodyStyle(size: ZynvoType.sm, color: p.textSec),
        ),
        actions: [
          TextButton(
            onPressed: () {
              ZynvoHaptics.tap();
              Navigator.of(ctx).pop(false);
            },
            child: Text('Cancel', style: p.bodyStyle(color: p.muted)),
          ),
          TextButton(
            onPressed: () {
              ZynvoHaptics.heavy();
              Navigator.of(ctx).pop(true);
            },
            child: Text(
              'Remove',
              style: p.bodyStyle(color: p.danger, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ble.removeSavedController(unit.deviceId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);

    return AnimatedBuilder(
      animation: ble,
      builder: (context, _) {
        final saved = ble.savedControllers;
        final t = ble.telemetry;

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
                  borderRadius: BorderRadius.circular(ZynvoRadius.control),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Controllers',
                    style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
                  ),
                  GestureDetector(
                    onTap: () {
                      ZynvoHaptics.tap();
                      onAddNew();
                    },
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: p.accent,
                        borderRadius: BorderRadius.circular(ZynvoRadius.control),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 16, color: p.onAccent),
                          const SizedBox(width: 4),
                          Text(
                            'Add Controller',
                            style: p.bodyStyle(
                              size: ZynvoType.xs,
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
              if (saved.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'No controllers added yet',
                    style: p.bodyStyle(size: ZynvoType.sm, color: p.muted),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: saved.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 9),
                    itemBuilder: (context, idx) {
                      final unit = saved[idx];
                      final isConnected = t.connected &&
                          ble.connectedDeviceId == unit.deviceId;
                      return GestureDetector(
                        onTap: ble.isConnecting
                            ? null
                            : () async {
                                ZynvoHaptics.heavy();
                                if (isConnected) {
                                  if (context.mounted) Navigator.of(context).pop();
                                  return;
                                }
                                final ok =
                                    await ble.connectToSavedController(unit);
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
                            borderRadius: BorderRadius.circular(ZynvoRadius.card),
                            border: Border.all(
                              color: isConnected
                                  ? p.ok.withAlpha(110)
                                  : p.border,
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
                                        size: ZynvoType.sm,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      isConnected
                                          ? 'Connected'
                                          : unit.bleName,
                                      style: p.monoStyle(
                                        size: ZynvoType.xs,
                                        color: isConnected ? p.ok : p.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isConnected)
                                GestureDetector(
                                  onTap: () {
                                    ZynvoHaptics.heavy();
                                    ble.disconnect();
                                  },
                                  child: Container(
                                    margin: const EdgeInsets.only(right: 6),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.danger.withAlpha(26),
                                      borderRadius: BorderRadius.circular(ZynvoRadius.control),
                                    ),
                                    child: Text(
                                      'Disconnect',
                                      style: p.bodyStyle(
                                        size: ZynvoType.xs,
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
                                  ZynvoHaptics.tap();
                                  final nextName = await _promptControllerName(
                                    context,
                                    unit.customName,
                                    'Rename Controller',
                                  );
                                  if (nextName != null && nextName.isNotEmpty) {
                                    await ble.renameSavedController(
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
                                onPressed: () {
                                  ZynvoHaptics.tap();
                                  _confirmDelete(context, unit);
                                },
                              ),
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
        borderRadius: BorderRadius.circular(ZynvoRadius.card),
        side: BorderSide(color: p.borderStrong),
      ),
      title: Text(
        widget.title,
        style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
      ),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        style: p.bodyStyle(size: ZynvoType.sm),
        decoration: InputDecoration(
          hintText: 'Controller Name',
          hintStyle: p.bodyStyle(size: ZynvoType.sm, color: p.muted),
          filled: true,
          fillColor: p.wellBg,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ZynvoRadius.control),
            borderSide: BorderSide(color: p.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ZynvoRadius.control),
            borderSide: BorderSide(color: p.accent),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            ZynvoHaptics.tap();
            Navigator.of(context).pop(null);
          },
          child: Text('Cancel', style: p.bodyStyle(color: p.muted)),
        ),
        TextButton(
          onPressed: () {
            ZynvoHaptics.heavy();
            Navigator.of(context).pop(_ctrl.text.trim());
          },
          child: Text(
            'Save',
            style: p.bodyStyle(color: p.accent, weight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
