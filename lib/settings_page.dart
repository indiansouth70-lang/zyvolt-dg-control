import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';
import 'ble_link.dart';
import 'controllers.dart';

class SettingItem {
  final String label;
  final String unit;
  final int min;
  final int max;
  final int step;
  final int defaultValue;
  int value;

  SettingItem(this.label, this.unit, this.min, this.max, this.step, int start)
      : defaultValue = start,
        value = start;
}

class SettingsPage extends StatefulWidget {
  final String controllerId;
  final String controllerName;
  final bool isActive;
  final BleLink? ble;

  const SettingsPage({
    super.key,
    required this.controllerId,
    required this.controllerName,
    this.isActive = true,
    this.ble,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool unlocked = false;
  bool unlocking = false;
  bool isLockedOut = false;
  bool autoSet = true;
  bool saving = false;
  bool hidePw = true;
  bool _hasLocalEdits = false;
  String? pwError;
  String _verifiedPin = '';
  int _lastSyncedVersion = -1;
  final TextEditingController pwController = TextEditingController();

  final List<SettingItem> autoItems = [
    SettingItem('DG Start Delay', 'sec', 0, 30, 1, 3),
    SettingItem('Crank On Time', 'sec', 1, 10, 1, 3),
    SettingItem('Crank Off Time', 'sec', 1, 10, 1, 3),
    SettingItem('Crank Attempts', 'times', 1, 10, 1, 5),
    SettingItem('DG Run Detect Delay', 'sec', 1, 10, 1, 3),
    SettingItem('DG Load Delay', 'sec', 1, 20, 1, 5),
    SettingItem('DG to Mains Transfer Delay', 'sec', 1, 20, 1, 3),
    SettingItem('DG Stop Delay', 'sec', 1, 60, 1, 10),
    SettingItem('Stop Relay Hold', 'sec', 1, 60, 1, 10),
  ];

  final List<SettingItem> manualItems = [
    SettingItem('DG Start Delay', 'sec', 0, 30, 1, 3),
    SettingItem('Crank On Time', 'sec', 1, 10, 1, 3),
    SettingItem('Crank Off Time', 'sec', 1, 10, 1, 3),
    SettingItem('Crank Attempts', 'times', 1, 10, 1, 5),
    SettingItem('DG Run Detect Delay', 'sec', 1, 10, 1, 3),
    SettingItem('DG Load Delay', 'sec', 1, 20, 1, 5),
    SettingItem('DG Stop Delay', 'sec', 1, 60, 1, 10),
    SettingItem('Stop Relay Hold', 'sec', 1, 60, 1, 10),
  ];

  String get _prefix => settingsKeyPrefix(widget.controllerId);

  @override
  void initState() {
    super.initState();
    widget.ble?.addListener(_onBleChanged);
    _loadSaved().then((_) => _applyBleSettingsIfUpdated());
  }

  Future<void> _persistToPhone({bool autoOnly = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (int i = 0; i < autoItems.length; i++) {
        await prefs.setInt('${_prefix}auto_v2_$i', autoItems[i].value);
      }
      if (!autoOnly) {
        for (int i = 0; i < manualItems.length; i++) {
          await prefs.setInt('${_prefix}manual_v2_$i', manualItems[i].value);
        }
      }
    } catch (_) {}
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        for (int i = 0; i < autoItems.length; i++) {
          final v = prefs.getInt('${_prefix}auto_v2_$i');
          autoItems[i].value = v == null
              ? autoItems[i].defaultValue
              : v.clamp(autoItems[i].min, autoItems[i].max);
        }
        for (int i = 0; i < manualItems.length; i++) {
          final v = prefs.getInt('${_prefix}manual_v2_$i');
          manualItems[i].value = v == null
              ? manualItems[i].defaultValue
              : v.clamp(manualItems[i].min, manualItems[i].max);
        }
      });
    } catch (_) {}
  }

  void _onBleChanged() {
    if (!mounted) return;
    final ble = widget.ble;
    if (ble != null && !ble.connected && (unlocked || _verifiedPin.isNotEmpty)) {
      setState(() {
        unlocked = false;
        _verifiedPin = '';
        _hasLocalEdits = false;
        isLockedOut = false;
        pwController.clear();
      });
    } else {
      // Keep connection status banner and button state in sync live
      setState(() {});
    }
    _applyBleSettingsIfUpdated();
  }

  Future<void> _applyBleSettingsIfUpdated({bool force = false}) async {
    final ble = widget.ble;
    if (ble == null || !mounted || saving) return;
    if (!force && _hasLocalEdits) return;
    if (!force && ble.settingsVersion == _lastSyncedVersion) return;

    final remoteAuto = ble.remoteAutoSettings;
    final remoteMan = ble.remoteManSettings;
    if (remoteAuto == null && remoteMan == null) return;

    _lastSyncedVersion = ble.settingsVersion;
    setState(() {
      if (remoteAuto != null && remoteAuto.length == autoItems.length) {
        for (int i = 0; i < autoItems.length; i++) {
          autoItems[i].value =
              remoteAuto[i].clamp(autoItems[i].min, autoItems[i].max);
        }
      }
      if (remoteMan != null && remoteMan.length == manualItems.length) {
        for (int i = 0; i < manualItems.length; i++) {
          manualItems[i].value =
              remoteMan[i].clamp(manualItems[i].min, manualItems[i].max);
        }
      }
    });
    await _persistToPhone();
  }

  bool _isAuthReject(String res) {
    return res == 'AUTH:LOCKED' ||
        res == 'AUTH:BAD' ||
        res.startsWith('AUTH:FAIL') ||
        res == 'ERR:UNPAIRED';
  }

  Future<void> _saveAll() async {
    if (saving) return;
    final ble = widget.ble;
    if (ble == null || !ble.connected) {
      showAppSnack(context, 'Connect controller first', isError: true);
      return;
    }
    if (ble.requiresPassword && !ble.paired) {
      showAppSnack(context, 'Controller password not verified', isError: true);
      return;
    }
    if (_verifiedPin.length != 4) {
      _lockNow();
      showAppSnack(context, 'Unlock with controller PIN first', isError: true);
      return;
    }

    final List<int> autoVals = autoItems.map((e) => e.value).toList();
    final List<int> manVals = manualItems.map((e) => e.value).toList();

    setState(() => saving = true);

    try {
      // 1. Save AUTO parameters first
      String resAuto = await ble.saveRemoteSettings(
        isAuto: true,
        pin: _verifiedPin,
        values: autoVals,
      );

      if (resAuto != 'OK' && !_isAuthReject(resAuto)) {
        await Future.delayed(const Duration(milliseconds: 350));
        if (!mounted) return;
        resAuto = await ble.saveRemoteSettings(
          isAuto: true,
          pin: _verifiedPin,
          values: autoVals,
        );
      }

      if (!mounted) return;

      if (resAuto == 'AUTH:LOCKED') {
        setState(() {
          unlocked = false;
          isLockedOut = true;
          _verifiedPin = '';
          _hasLocalEdits = false;
          pwController.clear();
          saving = false;
        });
        showAppSnack(context, 'Settings locked on controller', isError: true);
        return;
      }

      if (resAuto == 'ERR:UNPAIRED') {
        setState(() => saving = false);
        showAppSnack(context, 'Controller password not verified', isError: true);
        return;
      }

      if (_isAuthReject(resAuto)) {
        // Abort immediately without sending SET:MAN so we don't burn another PIN attempt
        setState(() => saving = false);
        _lockNow();
        showAppSnack(context, 'PIN rejected by controller', isError: true);
        return;
      }

      if (resAuto != 'OK') {
        setState(() => saving = false);
        showAppSnack(
          context,
          'Could not save Auto settings — try again',
          isError: true,
        );
        return;
      }

      // Persist confirmed Auto values locally right away
      await _persistToPhone(autoOnly: true);

      // 2. Save MANUAL parameters
      await Future.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;

      String resMan = await ble.saveRemoteSettings(
        isAuto: false,
        pin: _verifiedPin,
        values: manVals,
      );

      if (resMan != 'OK' && !_isAuthReject(resMan)) {
        await Future.delayed(const Duration(milliseconds: 350));
        if (!mounted) return;
        resMan = await ble.saveRemoteSettings(
          isAuto: false,
          pin: _verifiedPin,
          values: manVals,
        );
      }

      if (!mounted) return;

      if (resMan == 'AUTH:LOCKED') {
        setState(() {
          unlocked = false;
          isLockedOut = true;
          _verifiedPin = '';
          _hasLocalEdits = false;
          pwController.clear();
          saving = false;
        });
        showAppSnack(context, 'Settings locked on controller', isError: true);
        return;
      }

      if (_isAuthReject(resMan)) {
        setState(() => saving = false);
        _lockNow();
        showAppSnack(context, 'PIN rejected by controller', isError: true);
        return;
      }

      if (resMan == 'OK') {
        for (int i = 0; i < autoItems.length; i++) {
          autoItems[i].value = autoVals[i];
        }
        for (int i = 0; i < manualItems.length; i++) {
          manualItems[i].value = manVals[i];
        }
        _hasLocalEdits = false;
        _lastSyncedVersion = ble.settingsVersion;
        await _persistToPhone();
        setState(() => saving = false);
        await _applyBleSettingsIfUpdated(force: true);
        if (mounted) {
          showAppSnack(context, 'All settings saved to controller');
        }
      } else {
        setState(() => saving = false);
        showAppSnack(
          context,
          'Auto saved, Manual failed — tap Save to retry',
          isError: true,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => saving = false);
        showAppSnack(context, 'Save failed', isError: true);
      }
    }
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ble != widget.ble) {
      oldWidget.ble?.removeListener(_onBleChanged);
      widget.ble?.addListener(_onBleChanged);
    }
    if (!oldWidget.isActive && widget.isActive) {
      isLockedOut = false;
      pwError = null;
      if (unlocked && (widget.ble?.isReadyForControl ?? false)) {
        widget.ble!.sendCommand('SET:GET');
      }
    } else if (oldWidget.isActive && !widget.isActive) {
      unlocked = false;
      isLockedOut = false;
      _verifiedPin = '';
      _hasLocalEdits = false;
      pwError = null;
      pwController.clear();
      _loadSaved();
    }
  }

  @override
  void dispose() {
    widget.ble?.removeListener(_onBleChanged);
    _verifiedPin = '';
    pwController.dispose();
    super.dispose();
  }

  Future<void> _tryUnlock() async {
    if (unlocking) return;
    final pin = pwController.text.trim();
    if (pin.length != 4) {
      setState(() => pwError = 'Enter 4-digit PIN');
      return;
    }

    final ble = widget.ble;
    if (ble == null || !ble.connected) {
      setState(() => pwError = 'Connect to controller first');
      return;
    }
    if (ble.requiresPassword && !ble.paired) {
      setState(() => pwError = 'Controller password not verified');
      return;
    }

    setState(() {
      unlocking = true;
      pwError = null;
    });

    final res = await ble.verifyTechnicianPin(pin);
    if (!mounted) return;

    setState(() {
      unlocking = false;
      if (res == 'AUTH:OK') {
        unlocked = true;
        isLockedOut = false;
        _verifiedPin = pin;
        _hasLocalEdits = false;
        pwError = null;
        pwController.clear();
        Future.delayed(const Duration(milliseconds: 180), () {
          if (mounted && unlocked && ble.connected) {
            ble.sendCommand('SET:GET');
          }
        });
      } else if (res == 'AUTH:LOCKED') {
        unlocked = false;
        isLockedOut = true;
        _verifiedPin = '';
        _hasLocalEdits = false;
        pwError = null;
        pwController.clear();
      } else if (res == 'ERR:UNPAIRED') {
        pwError = 'Controller password not verified';
      } else if (res == 'AUTH:NOPIN') {
        pwError = 'Set PIN on controller display first';
      } else if (res == 'AUTH:BAD' || res.startsWith('AUTH:FAIL')) {
        pwError = 'Incorrect PIN';
      } else {
        pwError = 'Controller did not respond';
      }
    });
  }

  void _changeValue(SettingItem item, int direction) {
    final next = (item.value + direction * item.step).clamp(item.min, item.max);
    if (next == item.value) return;
    HapticFeedback.selectionClick();
    setState(() {
      _hasLocalEdits = true;
      item.value = next;
    });
  }

  Future<void> _editValueDirectly(SettingItem item) async {
    final ctrl = TextEditingController(text: '${item.value}');
    String? err;

    final result = await showDialog<int>(
      context: context,
      builder: (ctx) {
        final p = ctx.pal;
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            backgroundColor: p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: p.borderStrong),
            ),
            title: Text(
              item.label,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Valid range: ${item.min}–${item.max} ${item.unit}',
                  style: TextStyle(color: p.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: kTabularStyle.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    suffixText: item.unit,
                    errorText: err,
                  ),
                  onChanged: (_) {
                    if (err != null) setLocal(() => err = null);
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text('Cancel', style: TextStyle(color: p.textMuted)),
              ),
              FilledButton(
                onPressed: () {
                  final parsed = int.tryParse(ctrl.text.trim());
                  if (parsed == null || parsed < item.min || parsed > item.max) {
                    setLocal(
                      () => err = 'Enter ${item.min} to ${item.max}',
                    );
                    return;
                  }
                  Navigator.of(ctx).pop(parsed);
                },
                child: const Text('Apply'),
              ),
            ],
          ),
        );
      },
    );

    ctrl.dispose();
    if (result == null || result == item.value || !mounted) return;
    setState(() {
      _hasLocalEdits = true;
      item.value = result;
    });
  }

  void _resetDefaults() {
    final items = autoSet ? autoItems : manualItems;
    setState(() {
      for (final item in items) {
        item.value = item.defaultValue;
      }
      _hasLocalEdits = true;
    });
    showAppSnack(
      context,
      'Defaults loaded — tap Save to apply to controller',
    );
  }

  void _lockNow() {
    setState(() {
      unlocked = false;
      _verifiedPin = '';
      _hasLocalEdits = false;
      pwError = null;
      pwController.clear();
    });
    _loadSaved();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final bool bleReady = widget.ble?.isReadyForControl ?? false;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Controller Settings',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.controllerName,
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (unlocked && _hasLocalEdits)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.warning.withAlpha(28),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: p.warning.withAlpha(140)),
                  ),
                  child: Text(
                    'UNSAVED',
                    style: TextStyle(
                      color: p.warning,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: p.border),
            ),
            child: Row(
              children: [
                Icon(
                  bleReady
                      ? Icons.sync_rounded
                      : Icons.bluetooth_disabled_rounded,
                  size: 16,
                  color: bleReady ? p.ok : p.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    bleReady
                        ? 'Controller online — synced with unit EEPROM'
                        : 'Connect controller to unlock and modify timers',
                    style: TextStyle(
                      color: bleReady ? p.textSecondary : p.textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: isLockedOut
                ? KeyedSubtree(
                    key: const ValueKey('locked_out'),
                    child: _lockoutCard(p),
                  )
                : !unlocked
                    ? KeyedSubtree(
                        key: const ValueKey('pin_gate'),
                        child: _pinCard(p, bleReady),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('editor'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _settingsBody(p),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _lockoutCard(AppPalette p) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.danger.withAlpha(150)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_rounded, color: p.danger, size: 36),
          const SizedBox(height: 12),
          Text(
            'Settings Locked',
            style: TextStyle(
              color: p.danger,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Too many incorrect PIN attempts. Wait on the controller before retrying.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.textMuted, fontSize: 12.5, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _pinCard(AppPalette p, bool bleReady) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.admin_panel_settings_outlined,
                  color: p.accent, size: 20),
              const SizedBox(width: 8),
              Text(
                'Technician PIN Required',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Enter the 4-digit controller technician PIN to view and edit protection timers.',
            style: TextStyle(color: p.textMuted, fontSize: 12.5, height: 1.35),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: pwController,
            obscureText: hidePw,
            maxLength: 4,
            enabled: bleReady && !unlocking,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: kTabularStyle.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: 4,
            ),
            decoration: InputDecoration(
              hintText: '4-Digit PIN',
              errorText: pwError,
              counterText: '',
              suffixIcon: IconButton(
                onPressed: () => setState(() => hidePw = !hidePw),
                icon: Icon(
                  hidePw
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                ),
              ),
            ),
            onChanged: (_) {
              if (pwError != null) setState(() => pwError = null);
            },
            onSubmitted: (_) => _tryUnlock(),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: (!bleReady || unlocking) ? null : _tryUnlock,
              child: Text(unlocking ? 'Verifying...' : 'Unlock Settings'),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _settingsBody(AppPalette p) {
    final items = autoSet ? autoItems : manualItems;
    return [
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: true, label: Text('Auto Timers')),
            ButtonSegment(value: false, label: Text('Manual Timers')),
          ],
          selected: {autoSet},
          onSelectionChanged: (s) => setState(() => autoSet = s.first),
        ),
      ),
      const SizedBox(height: 12),
      for (int i = 0; i < items.length; i++) _settingRow(p, i + 1, items[i]),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: saving ? null : _lockNow,
              icon: const Icon(Icons.lock_outline_rounded, size: 17),
              label: const Text('Lock'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              onPressed: saving ? null : _saveAll,
              icon: saving
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: p.onAccent,
                      ),
                    )
                  : const Icon(Icons.save_outlined, size: 18),
              label: Text(saving ? 'Saving...' : 'Save to Controller'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: saving ? null : _resetDefaults,
          icon: Icon(Icons.restart_alt_rounded, size: 17, color: p.textMuted),
          label: Text(
            'Load Factory Defaults',
            style: TextStyle(color: p.textMuted, fontSize: 12.5),
          ),
        ),
      ),
    ];
  }

  Widget _settingRow(AppPalette p, int number, SettingItem item) {
    final atMin = item.value <= item.min;
    final atMax = item.value >= item.max;
    final unitText = item.unit.isEmpty ? '' : ' ${item.unit}';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              number.toString().padLeft(2, '0'),
              style: kTabularStyle.copyWith(
                color: p.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => _editValueDirectly(item),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Range ${item.min}–${item.max}$unitText  •  Tap value to type',
                      style: TextStyle(color: p.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _stepBtn(
            p,
            icon: Icons.remove_rounded,
            enabled: !atMin,
            onTap: () => _changeValue(item, -1),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => _editValueDirectly(item),
            child: Container(
              constraints: const BoxConstraints(minWidth: 56),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              alignment: Alignment.center,
              child: Text(
                '${item.value}$unitText',
                style: kTabularStyle.copyWith(
                  color: p.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          _stepBtn(
            p,
            icon: Icons.add_rounded,
            enabled: !atMax,
            onTap: () => _changeValue(item, 1),
          ),
        ],
      ),
    );
  }

  Widget _stepBtn(
    AppPalette p, {
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: enabled ? onTap : null,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: p.surfaceAlt,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enabled ? p.borderStrong : p.border,
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: enabled ? p.textPrimary : p.textMuted.withAlpha(110),
        ),
      ),
    );
  }
}
