import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'about_page.dart';
import 'app_theme.dart';
import 'app_updater.dart';
import 'ble_link.dart';
import 'controllers.dart';
import 'faults_page.dart';

class ControllerListPage extends StatefulWidget {
  final Widget Function(ControllerInfo controller) controllerBuilder;

  const ControllerListPage({
    super.key,
    required this.controllerBuilder,
  });

  @override
  State<ControllerListPage> createState() => _ControllerListPageState();
}

class _ControllerListPageState extends State<ControllerListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdater.checkOnStartup(context);
    });
  }

  void _openController(ControllerInfo info) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => widget.controllerBuilder(info),
      ),
    );
  }

  Future<void> _showAddDialog() async {
    if (controllerStore.value.length >= kMaxControllers) {
      showAppSnack(
        context,
        'Maximum $kMaxControllers controllers allowed',
        isError: true,
      );
      return;
    }

    final result = await showDialog<({String name, String code})>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AddControllerDialog(),
    );

    if (result == null || !mounted) return;
    final info = await addController(result.name, result.code);
    if (!mounted) return;
    showAppSnack(context, '${info.name} added');
  }

  Future<void> _showRenameDialog(ControllerInfo info) async {
    final ctrl = TextEditingController(text: info.name);
    String? err;

    final updated = await showDialog<String>(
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
              'Rename Controller',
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
                  'Name must match the controller Bluetooth name.',
                  style: TextStyle(color: p.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Controller Name',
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
                  final v = ctrl.text.trim();
                  if (v.isEmpty) {
                    setLocal(() => err = 'Enter controller name');
                    return;
                  }
                  if (controllerNameExists(v, excludeId: info.id)) {
                    setLocal(() => err = 'Controller already exists');
                    return;
                  }
                  Navigator.of(ctx).pop(v);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    );

    ctrl.dispose();
    if (updated == null || updated == info.name || !mounted) return;
    await renameController(info.id, updated);
    if (!mounted) return;
    showAppSnack(context, 'Renamed to $updated');
  }

  Future<void> _showUpdatePasswordDialog(ControllerInfo info) async {
    final ctrl = TextEditingController();
    bool obscure = true;
    String? err;

    final updated = await showDialog<String>(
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
              'Update Pairing Password',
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
                  'Update the stored password for ${info.name} without losing runtime hours or logs.',
                  style: TextStyle(color: p.textMuted, fontSize: 12.5, height: 1.35),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'Controller Password',
                    hintText: 'Enter new password',
                    errorText: err,
                    suffixIcon: IconButton(
                      onPressed: () => setLocal(() => obscure = !obscure),
                      icon: Icon(
                        obscure
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                      ),
                    ),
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
                  final v = ctrl.text.trim();
                  if (v.isEmpty) {
                    setLocal(() => err = 'Enter controller password');
                    return;
                  }
                  Navigator.of(ctx).pop(v);
                },
                child: const Text('Update'),
              ),
            ],
          ),
        );
      },
    );

    ctrl.dispose();
    if (updated == null || !mounted) return;
    final ok = await updateControllerCode(info.id, updated);
    if (!mounted) return;
    showAppSnack(
      context,
      ok
          ? 'Password updated for ${info.name}'
          : 'Updated for session (secure storage warning)',
      isError: !ok,
    );
  }

  Future<void> _confirmDelete(ControllerInfo info) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final p = ctx.pal;
        return AlertDialog(
          backgroundColor: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: p.borderStrong),
          ),
          title: Text(
            'Remove Controller',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            'Remove "${info.name}" from this phone? Cached settings, runtime hours, and local logs for this unit will be cleared.',
            style: TextStyle(color: p.textSecondary, fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancel', style: TextStyle(color: p.textMuted)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: p.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Remove'),
            ),
          ],
        );
      },
    );

    if (ok != true || !mounted) return;
    await deleteController(info.id);
    disposeFaultStoresFor(info.id);
    if (!mounted) return;
    showAppSnack(context, '${info.name} removed');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const ZyvoltLogoMark(size: 32, radius: 7),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ZYVOLT',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
                Text(
                  'DG Controllers',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            onPressed: () =>
                AppThemeController.instance.toggleBrightness(context),
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 21,
            ),
          ),
          IconButton(
            tooltip: 'About & Support',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AboutPage()),
              );
            },
            icon: const Icon(Icons.info_outline_rounded, size: 21),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ValueListenableBuilder<List<ControllerInfo>>(
        valueListenable: controllerStore,
        builder: (context, list, _) {
          if (list.isEmpty) {
            return _emptyState(p);
          }

          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Row(
                  children: [
                    Text(
                      'SAVED UNITS',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${list.length} / $kMaxControllers',
                      style: kTabularStyle.copyWith(
                        color: p.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final info in list) _controllerCard(p, info),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
        elevation: 2,
        onPressed: _showAddDialog,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text(
          'Add Controller',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _emptyState(AppPalette p) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 380),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.borderStrong),
                  ),
                  child: Icon(
                    Icons.electrical_services_rounded,
                    color: p.accent,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'No Controllers Added',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Pair a ZYVOLT DG controller over Bluetooth using its device name, password, and on-screen OTP.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _showAddDialog,
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: const Text('Pair First Controller'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _controllerCard(AppPalette p, ControllerInfo info) {
    final hasPassword = info.code.trim().isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openController(info),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: p.borderStrong),
                  ),
                  child: Icon(
                    Icons.memory_rounded,
                    color: p.accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(
                            hasPassword
                                ? Icons.lock_outline_rounded
                                : Icons.lock_open_rounded,
                            size: 13,
                            color: p.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            hasPassword ? 'Password protected' : 'No password',
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: p.textMuted, size: 22),
                PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert_rounded, color: p.textMuted, size: 20),
                  color: p.surfaceAlt,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(color: p.borderStrong),
                  ),
                  onSelected: (choice) {
                    if (choice == 'rename') {
                      _showRenameDialog(info);
                    } else if (choice == 'password') {
                      _showUpdatePasswordDialog(info);
                    } else if (choice == 'delete') {
                      _confirmDelete(info);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'rename',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 18, color: p.textSecondary),
                          const SizedBox(width: 10),
                          Text('Rename', style: TextStyle(color: p.textPrimary)),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'password',
                      child: Row(
                        children: [
                          Icon(Icons.key_outlined, size: 18, color: p.textSecondary),
                          const SizedBox(width: 10),
                          Text(
                            'Update Password',
                            style: TextStyle(color: p.textPrimary),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, size: 18, color: p.danger),
                          const SizedBox(width: 10),
                          Text('Remove', style: TextStyle(color: p.danger)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddControllerDialog extends StatefulWidget {
  const _AddControllerDialog();

  @override
  State<_AddControllerDialog> createState() => _AddControllerDialogState();
}

class _AddControllerDialogState extends State<_AddControllerDialog> {
  final _nameCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  BleOtpSession? _session;
  Timer? _otpTimer;
  int _otpSecondsLeft = 0;

  bool _otpStep = false;
  bool _busy = false;
  bool _obscureCode = true;
  bool _completed = false;
  String? _statusMsg;
  String? _errorMsg;

  @override
  void dispose() {
    _otpTimer?.cancel();
    if (!_completed) {
      _session?.cancelAndClose(sendCancel: true);
    }
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _startOtpCountdown() {
    _otpTimer?.cancel();
    _otpSecondsLeft = 90;
    _otpTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_otpSecondsLeft <= 1) {
        t.cancel();
        setState(() => _otpSecondsLeft = 0);
      } else {
        setState(() => _otpSecondsLeft--);
      }
    });
  }

  String _mapBleError(String res) {
    if (res == 'CANCELLED') return '';
    if (res == 'BT_OFF') return 'Turn ON Bluetooth and try again';
    if (res == 'NO_PERM') return 'Allow Nearby Devices permission in Settings';
    if (res == 'NOT_FOUND') {
      return 'Controller not found nearby. Check power and exact BLE name.';
    }
    if (res == 'PAIR:LOCKED') {
      return 'Too many failed attempts. Wait on controller and retry.';
    }
    if (res.startsWith('PAIR:FAIL')) {
      return 'Incorrect controller password';
    }
    if (res == 'OTP:EXPIRED') {
      return 'OTP expired. Tap Resend OTP.';
    }
    if (res == 'OTP:LOCKED' || res == 'OTP:MAXFAIL') {
      return 'Too many wrong OTP tries. Wait and request a new OTP.';
    }
    if (res.startsWith('OTP:BAD')) {
      return 'Wrong 6-digit OTP';
    }
    if (res == 'NO_RESPONSE') {
      return 'Controller did not respond in time';
    }
    if (res == 'DISCONNECTED') {
      return 'Bluetooth disconnected — try again';
    }
    return 'Verification failed ($res)';
  }

  Future<void> _requestOtp() async {
    final name = _nameCtrl.text.trim();
    final code = _codeCtrl.text.trim();

    if (name.isEmpty) {
      setState(() => _errorMsg = 'Enter controller Bluetooth name');
      return;
    }
    if (controllerNameExists(name)) {
      setState(() => _errorMsg = 'This controller is already added');
      return;
    }
    if (code.isEmpty) {
      setState(() => _errorMsg = 'Enter controller pairing password');
      return;
    }

    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = 'Scanning & verifying password...';
    });

    await _session?.cancelAndClose(sendCancel: false);
    final session = BleOtpSession();
    _session = session;

    final res = await session.startAndRequestOtp(name, code);
    if (!mounted) return;

    if (res == 'OTP:SENT') {
      _startOtpCountdown();
      setState(() {
        _busy = false;
        _otpStep = true;
        _statusMsg = null;
        _errorMsg = null;
      });
    } else {
      final msg = _mapBleError(res);
      setState(() {
        _busy = false;
        _statusMsg = null;
        _errorMsg = msg.isEmpty ? null : msg;
      });
    }
  }

  Future<void> _resendOtp() async {
    if (_busy || _session == null) return;
    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = 'Requesting new OTP...';
    });

    final res = await _session!.resendOtp();
    if (!mounted) return;

    if (res == 'OTP:SENT') {
      _otpCtrl.clear();
      _startOtpCountdown();
      setState(() {
        _busy = false;
        _statusMsg = null;
      });
    } else {
      final msg = _mapBleError(res);
      setState(() {
        _busy = false;
        _statusMsg = null;
        _errorMsg = msg.isEmpty ? null : msg;
      });
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length != 6) {
      setState(() => _errorMsg = 'Enter the 6-digit OTP shown on controller');
      return;
    }

    setState(() {
      _busy = true;
      _errorMsg = null;
      _statusMsg = 'Verifying OTP...';
    });

    final res = await (_session?.verifyOtp(otp) ?? Future.value('ERROR'));
    if (!mounted) return;

    if (res == 'OTP:OK') {
      _completed = true;
      _otpTimer?.cancel();
      await _session?.cancelAndClose(sendCancel: false);
      if (!mounted) return;
      Navigator.of(context).pop((
        name: _nameCtrl.text.trim(),
        code: _codeCtrl.text.trim(),
      ));
    } else {
      final msg = _mapBleError(res);
      setState(() {
        _busy = false;
        _statusMsg = null;
        _errorMsg = msg.isEmpty ? null : msg;
      });
    }
  }

  Future<void> _cancel() async {
    _otpTimer?.cancel();
    final session = _session;
    _session = null;
    // Immediately abort any active scan/connect so user is never trapped
    await session?.cancelAndClose(sendCancel: _otpStep);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: AlertDialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.borderStrong),
        ),
        title: Row(
          children: [
            Icon(
              _otpStep ? Icons.verified_user_outlined : Icons.bluetooth_searching,
              color: p.accent,
              size: 21,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _otpStep ? 'Enter Display OTP' : 'Pair Controller',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!_otpStep) ...[
                Text(
                  'Enter the Bluetooth name and pairing password shown on the ZYVOLT unit.',
                  style: TextStyle(color: p.textMuted, fontSize: 12.5, height: 1.35),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _nameCtrl,
                  enabled: !_busy,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Controller Name',
                    hintText: 'e.g. ZYVOLT-DG-01',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _codeCtrl,
                  enabled: !_busy,
                  obscureText: _obscureCode,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _requestOtp(),
                  decoration: InputDecoration(
                    labelText: 'Pairing Password',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureCode = !_obscureCode),
                      icon: Icon(
                        _obscureCode
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  'Read the 6-digit OTP displayed on ${_nameCtrl.text.trim()} screen.',
                  style: TextStyle(color: p.textSecondary, fontSize: 12.5, height: 1.35),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _otpCtrl,
                  enabled: !_busy,
                  autofocus: true,
                  maxLength: 6,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textAlign: TextAlign.center,
                  style: kTabularStyle.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 6,
                  ),
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: '000000',
                  ),
                  onSubmitted: (_) => _verifyOtp(),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      _otpSecondsLeft > 0
                          ? 'Expires in ${_otpSecondsLeft}s'
                          : 'OTP expired',
                      style: kTabularStyle.copyWith(
                        color: _otpSecondsLeft > 0 ? p.textMuted : p.warning,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _busy ? null : _resendOtp,
                      child: const Text('Resend OTP'),
                    ),
                  ],
                ),
              ],
              if (_busy && _statusMsg != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: p.accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _statusMsg!,
                        style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ],
              if (_errorMsg != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.danger.withAlpha(24),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.danger.withAlpha(110)),
                  ),
                  child: Text(
                    _errorMsg!,
                    style: TextStyle(
                      color: p.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _cancel,
            child: Text('Cancel', style: TextStyle(color: p.textMuted)),
          ),
          FilledButton(
            onPressed: _busy ? null : (_otpStep ? _verifyOtp : _requestOtp),
            child: Text(_otpStep ? 'Verify & Add' : 'Continue'),
          ),
        ],
      ),
    );
  }
}
