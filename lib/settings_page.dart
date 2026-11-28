import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const panel = Color(0xFF1B2D42);
  static const muted = Color(0xFF9FB0C2);
  static const red = Color(0xFFFF5964);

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
    SettingItem('DG START DELAY', 'sec', 0, 30, 1, 3),
    SettingItem('CRANK ON TIME', 'sec', 1, 10, 1, 3),
    SettingItem('CRANK OFF TIME', 'sec', 1, 10, 1, 3),
    SettingItem('CRANK ATTEMPT', 'times', 1, 10, 1, 5),
    SettingItem('DG RUN DETECT DELAY', 'sec', 1, 10, 1, 3),
    SettingItem('DG LOAD DELAY', 'sec', 1, 20, 1, 5),
    SettingItem('DG TO MAINS LOAD DELAY', 'sec', 1, 20, 1, 3),
    SettingItem('DG STOP DELAY', 'sec', 1, 60, 1, 10),
    SettingItem('STOP RELAY HOLD', 'sec', 1, 60, 1, 10),
  ];

  final List<SettingItem> manualItems = [
    SettingItem('DG START DELAY', 'sec', 0, 30, 1, 3),
    SettingItem('CRANK ON TIME', 'sec', 1, 10, 1, 3),
    SettingItem('CRANK OFF TIME', 'sec', 1, 10, 1, 3),
    SettingItem('CRANK ATTEMPT', 'times', 1, 10, 1, 5),
    SettingItem('DG RUN DETECT DELAY', 'sec', 1, 10, 1, 3),
    SettingItem('DG LOAD DELAY', 'sec', 1, 20, 1, 5),
    SettingItem('DG STOP DELAY', 'sec', 1, 60, 1, 10),
    SettingItem('STOP RELAY HOLD', 'sec', 1, 60, 1, 10),
  ];

  String get _prefix => settingsKeyPrefix(widget.controllerId);

  @override
  void initState() {
    super.initState();
    widget.ble?.addListener(_onBleChanged);
    _loadSaved().then((_) => _applyBleSettingsIfUpdated());
  }

  void _showMessage(String text, {int seconds = 2}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          text,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: seconds),
      ),
    );
  }

  Future<void> _persistToPhone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (int i = 0; i < autoItems.length; i++) {
        await prefs.setInt('${_prefix}auto_v2_$i', autoItems[i].value);
      }
      for (int i = 0; i < manualItems.length; i++) {
        await prefs.setInt('${_prefix}manual_v2_$i', manualItems[i].value);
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
    final ble = widget.ble;
    if (ble != null && !ble.connected && (unlocked || _verifiedPin.isNotEmpty)) {
      if (mounted) {
        setState(() {
          unlocked = false;
          _verifiedPin = '';
          _hasLocalEdits = false;
          isLockedOut = false;
          pwController.clear();
        });
      }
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
      _showMessage('Connect controller first');
      return;
    }
    if (ble.pairPassword.trim().isNotEmpty && !ble.paired) {
      _showMessage('Controller password not verified');
      return;
    }
    if (_verifiedPin.length != 4) {
      _lockNow();
      _showMessage('Unlock with controller PIN first');
      return;
    }

    // Snapshot user edits BEFORE any BLE transfer so SET:AUTO reply cannot overwrite Manual
    final List<int> autoVals = autoItems.map((e) => e.value).toList();
    final List<int> manVals = manualItems.map((e) => e.value).toList();

    setState(() => saving = true);
    String message = 'Sync failed — try again';

    try {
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

      if (resAuto == 'AUTH:LOCKED') {
        if (mounted) {
          setState(() {
            unlocked = false;
            isLockedOut = true;
            _verifiedPin = '';
            _hasLocalEdits = false;
            pwController.clear();
            saving = false;
          });
        }
        _showMessage('SETTINGS LOCKED');
        return;
      }

      if (resAuto == 'ERR:UNPAIRED') {
        if (mounted) setState(() => saving = false);
        _showMessage('Controller password not verified');
        return;
      }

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

      if (resMan == 'AUTH:LOCKED') {
        if (mounted) {
          setState(() {
            unlocked = false;
            isLockedOut = true;
            _verifiedPin = '';
            _hasLocalEdits = false;
            pwController.clear();
            saving = false;
          });
        }
        _showMessage('SETTINGS LOCKED');
        return;
      }

      if (resAuto == 'OK' && resMan == 'OK') {
        for (int i = 0; i < autoItems.length; i++) {
          autoItems[i].value = autoVals[i];
        }
        for (int i = 0; i < manualItems.length; i++) {
          manualItems[i].value = manVals[i];
        }
        _hasLocalEdits = false;
        _lastSyncedVersion = ble.settingsVersion;
        await _persistToPhone();
        message = 'Settings saved to controller';
      } else if (_isAuthReject(resAuto) || _isAuthReject(resMan)) {
        _lockNow();
        message = 'PIN rejected by controller';
      }
    } catch (_) {
      message = 'Save failed';
    }

    if (!mounted) return;
    setState(() => saving = false);
    if (message == 'Settings saved to controller') {
      await _applyBleSettingsIfUpdated(force: true);
    }
    _showMessage(message, seconds: 2);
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
      if (unlocked && widget.ble != null && widget.ble!.connected) {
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
    if (ble.pairPassword.trim().isNotEmpty && !ble.paired) {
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
        pwError = 'Wrong PIN';
      } else {
        pwError = 'Controller did not respond';
      }
    });
  }

  void changeValue(SettingItem item, int direction) {
    setState(() {
      _hasLocalEdits = true;
      item.value = (item.value + direction * item.step).clamp(item.min, item.max);
    });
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
    final bool bleOn = widget.ble?.connected ?? false;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 110),
        children: [
          const Text('SETTINGS',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, letterSpacing: 2)),
          const SizedBox(height: 4),
          Text(
            widget.controllerName,
            style: const TextStyle(
                color: orange, fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 1.2),
          ),
          const SizedBox(height: 6),
          Text(
            bleOn
                ? 'Controller online — synced with unit.'
                : 'Connect controller to unlock & edit settings.',
            style: TextStyle(color: bleOn ? cyan : muted, fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: isLockedOut
                ? KeyedSubtree(key: const ValueKey('stealth_lock'), child: _stealthLockedCard())
                : !unlocked
                    ? KeyedSubtree(key: const ValueKey('locked'), child: _passwordCard())
                    : KeyedSubtree(
                        key: const ValueKey('unlocked'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _settingsBody(),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _stealthLockedCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: red.withOpacity(.55)),
      ),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock, color: red, size: 40),
          SizedBox(height: 14),
          Text(
            'SETTINGS LOCKED',
            style: TextStyle(
              color: red,
              fontSize: 18,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.8,
            ),
          ),
        ],
      ),
    );
  }

  Widget _passwordCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: orange.withOpacity(.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_outline, color: orange),
              SizedBox(width: 10),
              Text('ENTER TECHNICIAN PIN',
                  style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: pwController,
            obscureText: hidePw,
            maxLength: 4,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              hintText: '4-Digit Controller PIN',
              errorText: pwError,
              border: const OutlineInputBorder(),
              counterText: '',
              suffixIcon: IconButton(
                onPressed: () => setState(() => hidePw = !hidePw),
                icon: Icon(hidePw ? Icons.visibility_off : Icons.visibility),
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
              onPressed: unlocking ? null : _tryUnlock,
              style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.black),
              child: Text(
                unlocking ? 'VERIFYING...' : 'UNLOCK',
                style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _settingsBody() {
    final items = autoSet ? autoItems : manualItems;
    return [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: true, label: Text('AUTO SETTINGS')),
          ButtonSegment(value: false, label: Text('MANUAL SETTINGS')),
        ],
        selected: {autoSet},
        showSelectedIcon: false,
        style: ButtonStyle(
          textStyle: WidgetStateProperty.all(
              const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
        ),
        onSelectionChanged: (s) => setState(() => autoSet = s.first),
      ),
      const SizedBox(height: 14),
      for (int i = 0; i < items.length; i++) _settingRow(i + 1, items[i]),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _lockNow,
              icon: const Icon(Icons.lock_outline),
              label: const Text('LOCK'),
              style: OutlinedButton.styleFrom(
                  foregroundColor: cyan, side: const BorderSide(color: cyan)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: saving ? null : _saveAll,
              icon: const Icon(Icons.save_outlined),
              label: Text(saving ? 'SAVING...' : 'SAVE'),
              style: FilledButton.styleFrom(
                  backgroundColor: orange, foregroundColor: Colors.black),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _settingRow(int number, SettingItem item) {
    final unitText = item.unit.isEmpty ? '' : ' ${item.unit}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(.06)),
      ),
      child: Row(
        children: [
          Text('$number',
              style: const TextStyle(
                  color: orange, fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.label,
                    style: const TextStyle(
                        fontSize: 12, color: muted, fontWeight: FontWeight.bold)),
                const SizedBox(height: 3),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: Align(
                    key: ValueKey('${item.label}:${item.value}'),
                    alignment: Alignment.centerLeft,
                    child: Text('${item.value}$unitText',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => changeValue(item, -1),
            icon: const Icon(Icons.remove_circle_outline),
            color: cyan,
          ),
          IconButton(
            onPressed: () => changeValue(item, 1),
            icon: const Icon(Icons.add_circle_outline),
            color: orange,
          ),
        ],
      ),
    );
  }
}
