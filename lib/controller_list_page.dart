import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'about_page.dart';
import 'app_updater.dart';
import 'ble_link.dart';
import 'controllers.dart';

const String _kListLogo = 'file_000000003ec48208af56d581a069948c.png';

class ControllerListPage extends StatefulWidget {
  final void Function(BuildContext context, ControllerInfo controller) openController;

  const ControllerListPage({super.key, required this.openController});

  @override
  State<ControllerListPage> createState() => _ControllerListPageState();
}

class _ControllerListPageState extends State<ControllerListPage> {
  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const panel = Color(0xFF1B2D42);
  static const muted = Color(0xFF9FB0C2);
  static const red = Color(0xFFFF5964);

  bool loaded = false;

  @override
  void initState() {
    super.initState();
    loadControllers().then((_) {
      if (mounted) setState(() => loaded = true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppUpdater.checkOnStartup(context);
    });
  }

  void _snack(String text) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        backgroundColor: panel,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  List<String> _names({String? exceptId}) {
    return [
      for (final c in controllerStore.value)
        if (c.id != exceptId) c.name.toLowerCase(),
    ];
  }

  Future<void> _add() async {
    if (controllerStore.value.length >= kMaxControllers) {
      _snack('Maximum $kMaxControllers controllers');
      return;
    }
    final result = await showDialog<List<String>>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _NameCodeDialog(
        title: 'Add controller',
        initialName: '',
        askCode: true,
        confirmLabel: 'VERIFY & ADD',
        existingNames: _names(),
      ),
    );
    if (result == null) return;
    await addController(result[0], result[1]);
    if (mounted) _snack('Controller verified & added');
  }

  Future<void> _rename(ControllerInfo c) async {
    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => _NameCodeDialog(
        title: 'Rename controller',
        initialName: c.name,
        askCode: false,
        confirmLabel: 'SAVE',
        existingNames: _names(exceptId: c.id),
      ),
    );
    if (result == null) return;
    await renameController(c.id, result[0]);
  }

  Future<void> _delete(ControllerInfo c) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Delete controller?'),
        content: Text('"${c.name}" and its saved settings will be removed from this phone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: red, foregroundColor: Colors.black),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await deleteController(c.id);
    }
  }

  void _showMenu(ControllerInfo c) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(c.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: cyan),
              title: const Text('RENAME'),
              onTap: () {
                Navigator.pop(ctx);
                _rename(c);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: red),
              title: const Text('DELETE'),
              onTap: () {
                Navigator.pop(ctx);
                _delete(c);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 8, 6),
              child: Row(
                children: [
                  ClipOval(
                    child: Image.asset(
                      _kListLogo,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      cacheWidth: 160,
                      errorBuilder: (context, error, stack) => Container(
                        width: 48,
                        height: 48,
                        color: panel,
                        child: const Icon(Icons.bolt, color: orange, size: 26),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('MY CONTROLLERS', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 2)),
                        Text('ZYVOLT DG CONTROL', style: TextStyle(fontSize: 10, color: muted, letterSpacing: 1.7)),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AboutPage())),
                    icon: const Icon(Icons.info_outline, color: muted),
                    tooltip: 'About',
                  ),
                ],
              ),
            ),
            Expanded(
              child: !loaded
                  ? const Center(child: CircularProgressIndicator(color: orange))
                  : ValueListenableBuilder<List<ControllerInfo>>(
                      valueListenable: controllerStore,
                      builder: (context, controllers, _) {
                        if (controllers.isEmpty) {
                          return _emptyState();
                        }
                        return ListView(
                          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                          children: [
                            for (int i = 0; i < controllers.length; i++) _animatedCard(controllers[i], i),
                            const SizedBox(height: 6),
                            const Center(
                              child: Text('Tap to open. Hold a card for options.',
                                  style: TextStyle(color: muted, fontSize: 10)),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: loaded ? _add : null,
                  icon: const Icon(Icons.add),
                  label: const Text('ADD CONTROLLER'),
                  style: FilledButton.styleFrom(
                    backgroundColor: orange,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    textStyle: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.developer_board, color: muted.withOpacity(.6), size: 56),
            const SizedBox(height: 14),
            const Text('No controllers yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text(
              'Tap ADD CONTROLLER, enter name & password, then enter the 6-digit OTP shown on controller LCD.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 12, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _animatedCard(ControllerInfo c, int index) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(c.id),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 260 + (index * 55).clamp(0, 300)),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - t)),
            child: child,
          ),
        );
      },
      child: _card(c),
    );
  }

  Widget _card(ControllerInfo c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => widget.openController(context, c),
          onLongPress: () => _showMenu(c),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: orange.withOpacity(.30)),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: orange.withOpacity(.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.electric_bolt, color: orange),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      const Row(
                        children: [
                          Icon(Icons.lock_outline, color: cyan, size: 13),
                          SizedBox(width: 5),
                          Text('Tap to open', style: TextStyle(color: muted, fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NameCodeDialog extends StatefulWidget {
  final String title;
  final String initialName;
  final bool askCode;
  final String confirmLabel;
  final List<String> existingNames;

  const _NameCodeDialog({
    required this.title,
    required this.initialName,
    required this.askCode,
    required this.confirmLabel,
    required this.existingNames,
  });

  @override
  State<_NameCodeDialog> createState() => _NameCodeDialogState();
}

class _NameCodeDialogState extends State<_NameCodeDialog> {
  static const orange = Color(0xFFFF9800);
  static const cyan = Color(0xFF10B8D0);
  static const muted = Color(0xFF9FB0C2);

  late final TextEditingController _name;
  final TextEditingController _code = TextEditingController();
  final TextEditingController _otp = TextEditingController();

  String? _nameError;
  String? _codeError;
  String? _otpError;
  bool _hidePin = true;
  bool _verifying = false;
  bool _otpStep = false;
  int _otpSecondsLeft = 0;
  Timer? _otpTimer;
  BleOtpSession? _otpSession;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _otpTimer?.cancel();
    _otpSession?.cancelAndClose();
    _name.dispose();
    _code.dispose();
    _otp.dispose();
    super.dispose();
  }

  void _startOtpCountdown() {
    _otpTimer?.cancel();
    setState(() => _otpSecondsLeft = 60);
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

  void _applyRequestError(String res, String name) {
    if (res == 'PAIR:LOCKED') {
      _codeError = 'Locked for 60s. Wait and retry.';
    } else if (res.startsWith('PAIR:FAIL:')) {
      final left = res.split(':').last;
      _codeError = 'Wrong password ($left tries left)';
    } else if (res == 'NOT_FOUND') {
      _nameError = 'Controller "$name" not found nearby';
    } else if (res == 'BT_OFF') {
      _nameError = 'Turn ON Bluetooth first';
    } else if (res == 'NO_PERM') {
      _nameError = 'Allow Nearby Devices permission in Settings';
    } else {
      _codeError = 'Could not reach controller';
    }
  }

  Future<void> _confirm() async {
    if (_verifying) return;

    final name = _name.text.trim();
    if (!widget.askCode) {
      if (name.isEmpty) {
        setState(() => _nameError = 'Enter a controller name');
        return;
      }
      if (widget.existingNames.contains(name.toLowerCase())) {
        setState(() => _nameError = 'This name is already used');
        return;
      }
      Navigator.pop(context, [name, '']);
      return;
    }

    if (!_otpStep) {
      if (name.isEmpty) {
        setState(() => _nameError = 'Enter a controller name');
        return;
      }
      if (widget.existingNames.contains(name.toLowerCase())) {
        setState(() => _nameError = 'This name is already used');
        return;
      }
      final code = _code.text.trim();
      if (code.length < 4) {
        setState(() => _codeError = 'Enter valid pairing password (phone no.)');
        return;
      }

      setState(() {
        _verifying = true;
        _nameError = null;
        _codeError = null;
      });

      _otpSession?.cancelAndClose();
      _otpSession = BleOtpSession();
      final res = await _otpSession!.startAndRequestOtp(name, code);
      if (!mounted) return;

      if (res == 'OTP:SENT') {
        _otp.clear();
        setState(() {
          _verifying = false;
          _otpStep = true;
          _otpError = null;
        });
        _startOtpCountdown();
        return;
      }

      setState(() {
        _verifying = false;
        _applyRequestError(res, name);
      });
      return;
    }

    // Step 2: Verify 6-digit screen OTP
    final otp = _otp.text.trim();
    if (otp.length != 6) {
      setState(() => _otpError = 'Enter 6-digit OTP from controller LCD');
      return;
    }

    setState(() {
      _verifying = true;
      _otpError = null;
    });

    final res = await (_otpSession?.verifyOtp(otp) ?? Future.value('DISCONNECTED'));
    if (!mounted) return;

    if (res == 'OTP:OK') {
      _otpTimer?.cancel();
      await _otpSession?.cancelAndClose(sendCancel: false);
      if (!mounted) return;
      Navigator.pop(context, [name, _code.text.trim()]);
      return;
    }

    setState(() {
      _verifying = false;
      if (res.startsWith('OTP:BAD:')) {
        final left = res.split(':').last;
        _otpError = 'Wrong OTP ($left tries left)';
      } else if (res == 'OTP:EXPIRED') {
        _otpSecondsLeft = 0;
        _otpTimer?.cancel();
        _otpError = 'OTP expired. Tap RESEND OTP.';
      } else if (res == 'OTP:MAXFAIL') {
        _otpSecondsLeft = 0;
        _otpTimer?.cancel();
        _otpError = 'Too many wrong tries. Tap RESEND OTP.';
      } else {
        _otpError = 'Could not verify. Tap RESEND OTP.';
      }
    });
  }

  Future<void> _resendOtp() async {
    if (_verifying || _otpSession == null) return;
    setState(() {
      _verifying = true;
      _otpError = null;
    });
    final res = await _otpSession!.resendOtp();
    if (!mounted) return;
    if (res == 'OTP:SENT') {
      _otp.clear();
      setState(() {
        _verifying = false;
        _otpError = null;
      });
      _startOtpCountdown();
    } else {
      setState(() {
        _verifying = false;
        _otpError = 'Failed to get new OTP. Check controller.';
      });
    }
  }

  Future<void> _cancel() async {
    _otpTimer?.cancel();
    await _otpSession?.cancelAndClose();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1B2D42),
      title: Text(_otpStep ? 'Enter Screen OTP' : widget.title),
      content: SingleChildScrollView(
        child: !_otpStep
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _name,
                    enabled: !_verifying,
                    maxLength: 30,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Controller Name',
                      hintText: 'Enter controller name',
                      errorText: _nameError,
                    ),
                    onChanged: (_) {
                      if (_nameError != null) setState(() => _nameError = null);
                    },
                  ),
                  if (widget.askCode) ...[
                    const SizedBox(height: 6),
                    TextField(
                      controller: _code,
                      enabled: !_verifying,
                      maxLength: 15,
                      obscureText: _hidePin,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'Pairing Password',
                        hintText: 'Enter registered phone no.',
                        helperText: 'Registered phone number',
                        errorText: _codeError,
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _hidePin = !_hidePin),
                          icon: Icon(_hidePin ? Icons.visibility_off : Icons.visibility),
                        ),
                      ),
                      onChanged: (_) {
                        if (_codeError != null) setState(() => _codeError = null);
                      },
                    ),
                  ],
                  if (_verifying) ...[
                    const SizedBox(height: 12),
                    const Row(
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: orange),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Requesting OTP from controller...',
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cyan.withOpacity(.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cyan.withOpacity(.45)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _name.text.trim(),
                          style: const TextStyle(color: orange, fontWeight: FontWeight.w900, fontSize: 13),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Enter the 6-digit OTP displayed on the controller LCD screen.',
                          style: TextStyle(color: Colors.white, fontSize: 12, height: 1.35),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _otpSecondsLeft > 0
                              ? 'Valid for $_otpSecondsLeft sec'
                              : 'OTP expired — tap RESEND OTP',
                          style: TextStyle(
                            color: _otpSecondsLeft > 0 ? cyan : const Color(0xFFFF5964),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _otp,
                    enabled: !_verifying,
                    maxLength: 6,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 6,
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: '6-Digit Screen OTP',
                      hintText: '------',
                      counterText: '',
                      errorText: _otpError,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      if (_otpError != null) setState(() => _otpError = null);
                    },
                    onSubmitted: (_) => _confirm(),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: (!_verifying && _otpSecondsLeft <= 45) ? _resendOtp : null,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('RESEND OTP', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _verifying ? null : _cancel,
          child: const Text('CANCEL'),
        ),
        FilledButton(
          onPressed: _verifying ? null : _confirm,
          style: FilledButton.styleFrom(
            backgroundColor: orange,
            foregroundColor: Colors.black,
          ),
          child: Text(
            _verifying
                ? 'WAIT...'
                : (!widget.askCode
                    ? widget.confirmLabel
                    : (_otpStep ? 'VERIFY & ADD' : 'GET OTP')),
          ),
        ),
      ],
    );
  }
}
