import 'package:flutter/material.dart';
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
  static const demoPassword = '9800';

  bool unlocked = false;
  bool autoSet = true;
  bool saving = false;
  String? pwError;
  final TextEditingController pwController = TextEditingController();

  final List<SettingItem> autoItems = [
    SettingItem('DG START DELAY', 'sec', 0, 30, 1, 3),
    SettingItem('CRANK ON TIME', 'sec', 1, 10, 1, 3),
    SettingItem('CRANK OFF TIME', 'sec', 1, 10, 1, 3),
    SettingItem('CRANK ATTEMPT', 'times', 1, 10, 1, 5),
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
    SettingItem('DG LOAD DELAY', 'sec', 1, 20, 1, 5),
    SettingItem('DG STOP DELAY', 'sec', 1, 60, 1, 10),
    SettingItem('STOP RELAY HOLD', 'sec', 1, 60, 1, 10),
  ];

  String get _prefix => settingsKeyPrefix(widget.controllerId);

  @override
  void initState() {
    super.initState();
    _loadSaved();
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

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        for (int i = 0; i < autoItems.length; i++) {
          final v = prefs.getInt('${_prefix}auto_$i');
          autoItems[i].value = v == null
              ? autoItems[i].defaultValue
              : v.clamp(autoItems[i].min, autoItems[i].max);
        }
        for (int i = 0; i < manualItems.length; i++) {
          final v = prefs.getInt('${_prefix}manual_$i');
          manualItems[i].value = v == null
              ? manualItems[i].defaultValue
              : v.clamp(manualItems[i].min, manualItems[i].max);
        }
      });
    } catch (_) {}
  }

  Future<void> _saveAll() async {
    if (saving) return;
    setState(() => saving = true);
    String message = 'Saved on this phone';
    try {
      final prefs = await SharedPreferences.getInstance();
      for (int i = 0; i < autoItems.length; i++) {
        await prefs.setInt('${_prefix}auto_$i', autoItems[i].value);
      }
      for (int i = 0; i < manualItems.length; i++) {
        await prefs.setInt('${_prefix}manual_$i', manualItems[i].value);
      }

      if (widget.ble != null && widget.ble!.connected) {
        final autoPayload = autoItems.map((e) => e.value).join(',');
        final manPayload = manualItems.map((e) => e.value).join(',');
        final ok1 = await widget.ble!.sendCommand('SET:AUTO:$autoPayload');
        await Future.delayed(const Duration(milliseconds: 120));
        final ok2 = await widget.ble!.sendCommand('SET:MAN:$manPayload');
        message = (ok1 && ok2)
            ? 'Saved & synced to UNO EEPROM'
            : 'Saved on phone (ESP32 sync failed)';
      }
    } catch (_) {
      message = 'Save failed';
    }
    if (!mounted) return;
    setState(() => saving = false);
    _showMessage(message, seconds: 2);
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive) {
      unlocked = false;
      pwError = null;
      pwController.clear();
      _loadSaved();
    }
  }

  @override
  void dispose() {
    pwController.dispose();
    super.dispose();
  }

  void tryUnlock() {
    if (pwController.text == demoPassword) {
      setState(() {
        unlocked = true;
        pwError = null;
        pwController.clear();
      });
    } else {
      setState(() => pwError = 'Wrong password');
    }
  }

  void changeValue(SettingItem item, int direction) {
    setState(() {
      item.value = (item.value + direction * item.step).clamp(item.min, item.max);
    });
  }

  void _lockNow() {
    setState(() => unlocked = false);
    _loadSaved();
  }

  @override
  Widget build(BuildContext context) {
    final bool bleOn = widget.ble?.connected ?? false;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 110),
        children: [
          const Text('SETTINGS', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, letterSpacing: 2)),
          const SizedBox(height: 4),
          Text(
            widget.controllerName,
            style: const TextStyle(color: orange, fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 1.2),
          ),
          const SizedBox(height: 6),
          Text(
            bleOn
                ? 'ESP32 Connected: SAVE updates phone & UNO EEPROM.'
                : 'ESP32 Offline: SAVE stores on phone only.',
            style: TextStyle(color: bleOn ? cyan : muted, fontSize: 11, height: 1.4),
          ),
          const SizedBox(height: 18),
          if (!unlocked) _passwordCard() else ..._settingsBody(),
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
              Text('ENTER PASSWORD', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2)),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: pwController,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              hintText: 'Password',
              errorText: pwError,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => tryUnlock(),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: tryUnlock,
              style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.black),
              child: const Text('UNLOCK', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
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
          textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
        ),
        onSelectionChanged: (s) => setState(() => autoSet = s.first),
      ),
      const SizedBox(height: 14),
      for (int i = 0; i < items.length; i++) _settingRow(i + 1, items[i]),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _lockNow,
              icon: const Icon(Icons.lock_outline),
              label: const Text('LOCK'),
              style: OutlinedButton.styleFrom(foregroundColor: cyan, side: const BorderSide(color: cyan)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: saving ? null : _saveAll,
              icon: const Icon(Icons.save_outlined),
              label: Text(saving ? 'SAVING...' : 'SAVE'),
              style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.black),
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
          Text('$number', style: const TextStyle(color: orange, fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.label, style: const TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.bold)),
                const SizedBox(height: 3),
                Text('${item.value}$unitText', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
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
