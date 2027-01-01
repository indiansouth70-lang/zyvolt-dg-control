import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/controller_models.dart';
import '../services/ble_controller_service.dart';
import '../theme/zynvo_theme.dart';
import '../utils/haptics.dart';
import '../widgets/zynvo_brand_widgets.dart';

enum _SettingsTab { auto, manual, limits }

class SettingsScreen extends StatefulWidget {
  final BleControllerService ble;

  const SettingsScreen({super.key, required this.ble});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _pinInput = '';
  String _pinError = '';
  bool _verifying = false;
  bool _saving = false;
  _SettingsTab _tab = _SettingsTab.auto;
  final TextEditingController _newPinCtrl = TextEditingController();

  @override
  void dispose() {
    _newPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _onDigitTap(String digit) async {
    if (_verifying || _pinInput.length >= 4) return;
    ZynvoHaptics.tap();
    final next = '$_pinInput$digit';
    setState(() {
      _pinInput = next;
      _pinError = '';
    });

    if (next.length == 4) {
      setState(() => _verifying = true);
      final result = await widget.ble.unlockSettingsWithControllerPin(next);
      if (!mounted) return;
      if (result.status != PinAuthStatus.ok) {
        ZynvoHaptics.error();
      } else {
        ZynvoHaptics.heavy();
      }
      setState(() {
        _verifying = false;
        _pinInput = '';
        if (result.status != PinAuthStatus.ok) {
          _pinError = result.message;
        }
      });
    }
  }

  Future<void> _confirmPinReset() async {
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
          'Reset Controller PIN',
          style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
        ),
        content: Text(
          'Reset connected controller password back to 9800?',
          style: p.bodyStyle(size: ZynvoType.sm, color: p.textSec),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: p.bodyStyle(color: p.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Reset',
              style: p.bodyStyle(color: p.accent, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.ble.resetControllerPinToDefault();
    }
  }

  Future<void> _confirmResetDefaults() async {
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
          'Restore Defaults',
          style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
        ),
        content: Text(
          'Reset all timers, limits, and protection toggles to default values? Tap Save afterwards to apply to the controller.',
          style: p.bodyStyle(size: ZynvoType.sm, color: p.textSec),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: p.bodyStyle(color: p.muted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Restore',
              style: p.bodyStyle(color: p.accent, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      widget.ble.restoreDefaultSettings();
    }
  }

  Future<void> _handleLockTap() async {
    ZynvoHaptics.tap();
    if (!widget.ble.hasUnsavedSettingsChanges) {
      widget.ble.lockSettings();
      return;
    }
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
          'Unsaved Changes',
          style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
        ),
        content: Text(
          'You have unsaved settings changes. Discard them and lock?',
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
              'Discard & Lock',
              style: p.bodyStyle(color: p.danger, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (discard == true) {
      widget.ble.discardSettingsChanges(notify: false);
      widget.ble.lockSettings();
    }
  }

  String _formatCountdown(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final unlocked = widget.ble.settingsUnlocked;
    final dirty = widget.ble.hasUnsavedSettingsChanges;

    return Listener(
      onPointerDown: (_) {
        if (unlocked) widget.ble.touchSettingsActivity();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        physics: const BouncingScrollPhysics(),
        children: [
          // Header Row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Settings',
                      style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w600),
                    ),
                    if (unlocked && dirty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: p.warning.withAlpha(24),
                          borderRadius: BorderRadius.circular(ZynvoRadius.control),
                        ),
                        child: Text(
                          'Unsaved',
                          style: p.monoStyle(
                            size: ZynvoType.xs,
                            weight: FontWeight.w700,
                            color: p.warning,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (unlocked)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        decoration: BoxDecoration(
                          color: widget.ble.settingsAutoLockSeconds <= 20
                              ? p.warning.withAlpha(24)
                              : p.wellBg,
                          borderRadius: BorderRadius.circular(ZynvoRadius.control),
                          border: Border.all(
                            color: widget.ble.settingsAutoLockSeconds <= 20
                                ? p.warning.withAlpha(110)
                                : p.border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 12.5,
                              color: widget.ble.settingsAutoLockSeconds <= 20
                                  ? p.warning
                                  : p.muted,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formatCountdown(widget.ble.settingsAutoLockSeconds),
                              style: p.monoStyle(
                                size: ZynvoType.xs,
                                weight: FontWeight.w600,
                                color: widget.ble.settingsAutoLockSeconds <= 20
                                    ? p.warning
                                    : p.textSec,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: _handleLockTap,
                        child: Container(
                          height: 30,
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(
                            color: p.isDark
                                ? Colors.white.withAlpha(15)
                                : const Color(0xFF121316).withAlpha(15),
                            borderRadius: BorderRadius.circular(ZynvoRadius.control),
                            border: Border.all(color: p.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_outline_rounded, size: 13, color: p.textSec),
                              const SizedBox(width: 5),
                              Text(
                                'Lock',
                                style: p.bodyStyle(size: ZynvoType.xs, color: p.textSec),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          if (!unlocked) _buildPinGate(p) else _buildUnlockedBody(p),
        ],
      ),
    );
  }

  Widget _buildPinGate(ZynvoPalette p) {
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'CLR', '0', '⌫'];

    return ObsidianChassisCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.isDark
                      ? Colors.white.withAlpha(14)
                      : const Color(0xFF121316).withAlpha(14),
                  border: Border.all(color: p.borderStrong),
                ),
                child: Center(
                  child: _verifying
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: p.accent,
                          ),
                        )
                      : Icon(Icons.lock_outline_rounded, size: 17, color: p.accent),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Controller PIN',
                style: p.displayStyle(size: ZynvoType.sm, weight: FontWeight.w600),
              ),
            ],
          ),

          const SizedBox(height: 22),

          // 4 Recessed PIN Wells
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(4, (idx) {
              final filled = idx < _pinInput.length;
              return Container(
                width: 52,
                height: 52,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: p.wellBg,
                  borderRadius: BorderRadius.circular(ZynvoRadius.card),
                  border: Border.all(
                    color: filled ? p.accent : p.border,
                    width: filled ? 1.4 : 1.0,
                  ),
                ),
                child: Center(
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 140),
                    scale: filled ? 1.0 : 0.3,
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: filled ? p.accent : Colors.transparent,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),

          if (_pinError.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _pinError,
              style: p.bodyStyle(size: ZynvoType.xs, color: p.danger),
            ),
          ] else
            const SizedBox(height: 18),

          // Machined Alloy Keypad
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: keys.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.85,
            ),
            itemBuilder: (context, idx) {
              final k = keys[idx];
              final isAction = k == 'CLR' || k == '⌫';
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(ZynvoRadius.card),
                  onTap: () {
                    if (k == 'CLR') {
                      ZynvoHaptics.tap();
                      setState(() {
                        _pinInput = '';
                        _pinError = '';
                      });
                    } else if (k == '⌫') {
                      ZynvoHaptics.tap();
                      if (_pinInput.isNotEmpty) {
                        setState(() {
                          _pinInput = _pinInput.substring(0, _pinInput.length - 1);
                        });
                      }
                    } else {
                      _onDigitTap(k);
                    }
                  },
                  child: Ink(
                    decoration: BoxDecoration(
                      color: isAction
                          ? Colors.transparent
                          : p.isDark
                              ? Colors.white.withAlpha(13)
                              : const Color(0xFF121316).withAlpha(12),
                      borderRadius: BorderRadius.circular(ZynvoRadius.card),
                      border: isAction ? null : Border.all(color: p.border),
                    ),
                    child: Center(
                      child: Text(
                        k,
                        style: p.monoStyle(
                          size: isAction ? 13 : 16,
                          weight: FontWeight.w700,
                          color: k == 'CLR' ? p.muted : p.text,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildUnlockedBody(ZynvoPalette p) {
    final List<ControllerParam> activeList = switch (_tab) {
      _SettingsTab.auto => widget.ble.autoTimers,
      _SettingsTab.manual => widget.ble.manualTimers,
      _SettingsTab.limits => widget.ble.limitParams,
    };

    void updateParam(String id, int nextVal) {
      switch (_tab) {
        case _SettingsTab.auto:
          widget.ble.updateAutoParam(id, nextVal);
          break;
        case _SettingsTab.manual:
          widget.ble.updateManualParam(id, nextVal);
          break;
        case _SettingsTab.limits:
          widget.ble.updateLimitParam(id, nextVal);
          break;
      }
    }

    return Column(
      children: [
        // 3-Way Alloy Gliding Switch: Auto | Manual | Limits
        ObsidianSlidingSegment<_SettingsTab>(
          value: _tab,
          options: [
            SegmentOption(value: _SettingsTab.auto, label: 'Auto', dotColor: p.accent),
            SegmentOption(value: _SettingsTab.manual, label: 'Manual', dotColor: p.info),
            SegmentOption(value: _SettingsTab.limits, label: 'Limits', dotColor: p.ok),
          ],
          onChanged: (next) => setState(() => _tab = next),
        ),

        const SizedBox(height: 12),

        // Parameters Card
        ObsidianChassisCard(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
          child: Column(
            children: List.generate(activeList.length, (idx) {
              final item = activeList[idx];
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  border: idx > 0
                      ? Border(top: BorderSide(color: p.border))
                      : null,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: p.bodyStyle(size: ZynvoType.sm, weight: FontWeight.w500),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: p.wellBg,
                        borderRadius: BorderRadius.circular(ZynvoRadius.control),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _StepperIconButton(
                            icon: Icons.remove_rounded,
                            onTap: () => updateParam(item.id, item.value - item.step),
                          ),
                          SizedBox(
                            width: 50,
                            child: Text(
                              '${item.value}${item.unit}',
                              textAlign: TextAlign.center,
                              style: p.monoStyle(size: ZynvoType.xs, weight: FontWeight.w700),
                            ),
                          ),
                          _StepperIconButton(
                            icon: Icons.add_rounded,
                            onTap: () => updateParam(item.id, item.value + item.step),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),

        // Protection Toggles & Controller PIN Change/Reset (Under Limits Tab)
        if (_tab == _SettingsTab.limits) ...[
          const SizedBox(height: 12),
          ObsidianChassisCard(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
            child: Column(
              children: [
                _ToggleRow(
                  label: 'Open-Wire Protection',
                  value: widget.ble.openWireProtection,
                  onChanged: widget.ble.setOpenWireProtection,
                  showTopBorder: false,
                ),
                _ToggleRow(
                  label: 'Fault Buzzer Alarm',
                  value: widget.ble.faultBuzzerAlarm,
                  onChanged: widget.ble.setFaultBuzzerAlarm,
                  showTopBorder: true,
                ),

                // Change Controller PIN Row
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: p.border)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Controller PIN',
                          style: p.bodyStyle(size: ZynvoType.sm, weight: FontWeight.w500),
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        height: 32,
                        child: TextField(
                          controller: _newPinCtrl,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          maxLength: 4,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          style: p.monoStyle(size: ZynvoType.xs, weight: FontWeight.w700),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: '••••',
                            hintStyle: p.monoStyle(size: ZynvoType.xs, color: p.muted),
                            contentPadding: EdgeInsets.zero,
                            filled: true,
                            fillColor: p.wellBg,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(ZynvoRadius.control),
                              borderSide: BorderSide(color: p.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(ZynvoRadius.control),
                              borderSide: BorderSide(color: p.accent),
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: (!widget.ble.isUpdatingPin &&
                                _newPinCtrl.text.length == 4)
                            ? () async {
                                final ok = await widget.ble
                                    .changeControllerPin(_newPinCtrl.text);
                                if (ok && mounted) {
                                  _newPinCtrl.clear();
                                  setState(() {});
                                }
                              }
                            : null,
                        child: Container(
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: (!widget.ble.isUpdatingPin &&
                                    _newPinCtrl.text.length == 4)
                                ? p.accent
                                : p.isDark
                                    ? Colors.white.withAlpha(18)
                                    : const Color(0xFF121316).withAlpha(18),
                            borderRadius: BorderRadius.circular(ZynvoRadius.control),
                          ),
                          child: Center(
                            child: widget.ble.isUpdatingPin
                                ? SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                      color: p.textSec,
                                    ),
                                  )
                                : Text(
                                    'Set',
                                    style: p.bodyStyle(
                                      size: ZynvoType.xs,
                                      weight: FontWeight.w600,
                                      color: _newPinCtrl.text.length == 4
                                          ? p.onAccent
                                          : p.textSec,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Reset Controller PIN to Default (9800)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: p.border)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Reset PIN (9800)',
                          style: p.bodyStyle(size: ZynvoType.sm, weight: FontWeight.w500),
                        ),
                      ),
                      GestureDetector(
                        onTap: widget.ble.isUpdatingPin ? null : _confirmPinReset,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: widget.ble.isUpdatingPin ? 0.5 : 1.0,
                          child: Container(
                            height: 30,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: p.danger.withAlpha(24),
                              borderRadius: BorderRadius.circular(ZynvoRadius.control),
                              border: Border.all(color: p.danger.withAlpha(90)),
                            ),
                            child: Center(
                              child: Text(
                                'Reset',
                                style: p.bodyStyle(
                                  size: ZynvoType.xs,
                                  weight: FontWeight.w600,
                                  color: p.danger,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],

        if (widget.ble.settingsValidationError != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: p.danger.withAlpha(22),
              borderRadius: BorderRadius.circular(ZynvoRadius.control),
              border: Border.all(color: p.danger.withAlpha(105)),
            ),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, size: 17, color: p.danger),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.ble.settingsValidationError!,
                    style: p.bodyStyle(
                      size: ZynvoType.xs,
                      weight: FontWeight.w500,
                      color: p.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else if (widget.ble.hasHighCrankDurationWarning) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: p.warning.withAlpha(22),
              borderRadius: BorderRadius.circular(ZynvoRadius.control),
              border: Border.all(color: p.warning.withAlpha(105)),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 17, color: p.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Crank duration is above 15s — risk of starter overheating.',
                    style: p.bodyStyle(
                      size: ZynvoType.xs,
                      weight: FontWeight.w500,
                      color: p.warning,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 14),

        // Bottom Reset + Save to Controller Row
        Row(
          children: [
            GestureDetector(
              onTap: _confirmResetDefaults,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: p.isDark
                      ? Colors.white.withAlpha(15)
                      : const Color(0xFF121316).withAlpha(15),
                  borderRadius: BorderRadius.circular(ZynvoRadius.control),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, size: 15, color: p.textSec),
                    const SizedBox(width: 6),
                    Text(
                      'Reset',
                      style: p.bodyStyle(
                        size: ZynvoType.xs,
                        weight: FontWeight.w600,
                        color: p.textSec,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: (_saving ||
                        !widget.ble.telemetry.connected ||
                        widget.ble.settingsValidationError != null)
                    ? null
                    : () async {
                        if (widget.ble.hasHighCrankDurationWarning) {
                          final proceed = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              backgroundColor: p.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(ZynvoRadius.card),
                                side: BorderSide(color: p.warning.withAlpha(120)),
                              ),
                              title: Text(
                                'High Crank Duration',
                                style: p.displayStyle(
                                  size: ZynvoType.lg,
                                  weight: FontWeight.w600,
                                ),
                              ),
                              content: Text(
                                'Crank duration exceeds 15 seconds. Extended cranking can overheat the starter motor. Save anyway?',
                                style: p.bodyStyle(size: ZynvoType.sm, color: p.textSec),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () {
                                    ZynvoHaptics.tap();
                                    Navigator.of(ctx).pop(false);
                                  },
                                  child: Text(
                                    'Cancel',
                                    style: p.bodyStyle(color: p.muted),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    ZynvoHaptics.heavy();
                                    Navigator.of(ctx).pop(true);
                                  },
                                  child: Text(
                                    'Save Anyway',
                                    style: p.bodyStyle(
                                      color: p.warning,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (proceed != true) return;
                        }
                        ZynvoHaptics.heavy();
                        setState(() => _saving = true);
                        final ok = await widget.ble.saveSettingsToController();
                        if (!ok) ZynvoHaptics.error();
                        if (mounted) setState(() => _saving = false);
                      },
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: (widget.ble.telemetry.connected &&
                          widget.ble.settingsValidationError == null)
                      ? 1.0
                      : 0.45,
                  child: Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: p.isDark
                          ? const Color(0xFFF5F7FA)
                          : const Color(0xFF121316),
                      borderRadius: BorderRadius.circular(ZynvoRadius.control),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_saving)
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.isDark
                                  ? const Color(0xFF090B10)
                                  : Colors.white,
                            ),
                          )
                        else
                          Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: p.isDark
                                ? const Color(0xFF090B10)
                                : Colors.white,
                          ),
                        const SizedBox(width: 8),
                        Text(
                          'Save to Controller',
                          style: p.bodyStyle(
                            size: ZynvoType.sm,
                            weight: FontWeight.w600,
                            color: p.isDark
                                ? const Color(0xFF090B10)
                                : Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StepperIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _StepperIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.isDark ? Colors.white.withAlpha(18) : Colors.white,
        ),
        child: Icon(icon, size: 15, color: p.text),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool showTopBorder;

  const _ToggleRow({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.showTopBorder,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: showTopBorder ? Border(top: BorderSide(color: p.border)) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: p.bodyStyle(size: ZynvoType.sm, weight: FontWeight.w500),
            ),
          ),
          GestureDetector(
            onTap: () => onChanged(!value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 42,
              height: 24,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(ZynvoRadius.control),
                color: value
                    ? p.ok
                    : p.isDark
                        ? Colors.white.withAlpha(30)
                        : const Color(0xFF121316).withAlpha(36),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
