import 'package:flutter/material.dart';

import '../services/ble_controller_service.dart';
import '../theme/zynvo_theme.dart';
import '../utils/haptics.dart';
import '../widgets/zynvo_brand_widgets.dart';

/// Strict Add Controller screen requiring exact case-sensitive BLE name & password.
class AddControllerScreen extends StatefulWidget {
  final BleControllerService ble;
  final VoidCallback onConnected;
  final VoidCallback? onCancel;

  const AddControllerScreen({
    super.key,
    required this.ble,
    required this.onConnected,
    this.onCancel,
  });

  @override
  State<AddControllerScreen> createState() => _AddControllerScreenState();
}

class _AddControllerScreenState extends State<AddControllerScreen> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorText;
  String? _statusText;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_submitting) return;
    final exactName = _nameCtrl.text.trim();
    final password = _passCtrl.text.trim();

    if (exactName.isEmpty || password.isEmpty) {
      ZynvoHaptics.error();
      setState(() {
        _errorText = 'Enter exact controller name and exact password';
        _statusText = null;
      });
      return;
    }

    FocusScope.of(context).unfocus();
    ZynvoHaptics.heavy();
    setState(() {
      _submitting = true;
      _errorText = null;
      _statusText = 'Searching for "$exactName"...';
    });

    final result = await widget.ble.pairAndConnectByExactCredentials(
      exactName: exactName,
      password: password,
    );

    if (!mounted) return;

    if (result.status == PairStatus.ok) {
      setState(() {
        _submitting = false;
        _statusText = 'Connected & verified';
        _errorText = null;
      });
      widget.onConnected();
    } else {
      ZynvoHaptics.error();
      setState(() {
        _submitting = false;
        _statusText = null;
        _errorText = result.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);

    return Scaffold(
      backgroundColor: p.bg,
      body: ZynvoAmbientBackground(
        child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (widget.onCancel != null) ...[
                    GestureDetector(
                      onTap: _submitting
                          ? null
                          : () {
                              ZynvoHaptics.tap();
                              widget.onCancel!();
                            },
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.surface,
                          border: Border.all(color: p.border),
                        ),
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 16,
                          color: p.textSec,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ] else ...[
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
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Add Controller',
                          style: p.displayStyle(
                            size: ZynvoType.lg,
                            weight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Enter exact BLE name and password',
                          style: p.bodyStyle(size: ZynvoType.xs, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 28),

              ObsidianChassisCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Exact Controller Name',
                      style: p.bodyStyle(
                        size: ZynvoType.xs,
                        weight: FontWeight.w600,
                        color: p.textSec,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nameCtrl,
                      enabled: !_submitting,
                      textCapitalization: TextCapitalization.none,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      style: p.monoStyle(size: ZynvoType.sm, weight: FontWeight.w600),
                      decoration: InputDecoration(
                        hintText: 'Exact name on controller',
                        hintStyle: p.bodyStyle(size: ZynvoType.sm, color: p.muted),
                        prefixIcon: Icon(
                          Icons.memory_rounded,
                          size: 19,
                          color: p.accent,
                        ),
                        filled: true,
                        fillColor: p.wellBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(ZynvoRadius.control),
                          borderSide: BorderSide(color: p.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(ZynvoRadius.control),
                          borderSide: BorderSide(color: p.accent, width: 1.4),
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    Text(
                      'Exact Controller Password',
                      style: p.bodyStyle(
                        size: ZynvoType.xs,
                        weight: FontWeight.w600,
                        color: p.textSec,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _passCtrl,
                      enabled: !_submitting,
                      obscureText: _obscurePassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _connect(),
                      style: p.monoStyle(size: ZynvoType.sm, weight: FontWeight.w600),
                      decoration: InputDecoration(
                        hintText: 'Enter exact password',
                        hintStyle: p.bodyStyle(size: ZynvoType.sm, color: p.muted),
                        prefixIcon: Icon(
                          Icons.lock_outline_rounded,
                          size: 19,
                          color: p.accent,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 19,
                            color: p.muted,
                          ),
                          onPressed: () {
                            ZynvoHaptics.tap();
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                        filled: true,
                        fillColor: p.wellBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(ZynvoRadius.control),
                          borderSide: BorderSide(color: p.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(ZynvoRadius.control),
                          borderSide: BorderSide(color: p.accent, width: 1.4),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    Text(
                      'Name is case-sensitive. Make sure the controller is powered on and nearby.',
                      style: p.bodyStyle(size: ZynvoType.xs, color: p.muted),
                    ),

                    if (_errorText != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: p.danger.withAlpha(22),
                          borderRadius: BorderRadius.circular(ZynvoRadius.control),
                          border: Border.all(color: p.danger.withAlpha(90)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 17,
                              color: p.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorText!,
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
                    ],

                    if (_statusText != null && _errorText == null) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          if (_submitting)
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: p.accent,
                              ),
                            )
                          else
                            Icon(
                              Icons.check_circle_outline_rounded,
                              size: 16,
                              color: p.ok,
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _statusText!,
                              style: p.bodyStyle(
                                size: ZynvoType.xs,
                                weight: FontWeight.w500,
                                color: _submitting ? p.textSec : p.ok,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 20),

                    GestureDetector(
                      onTap: _submitting ? null : _connect,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 180),
                        opacity: _submitting ? 0.72 : 1.0,
                        child: Container(
                          height: 50,
                          decoration: BoxDecoration(
                            color: p.accent,
                            borderRadius: BorderRadius.circular(ZynvoRadius.control),
                          ),
                          child: Center(
                            child: _submitting
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: p.onAccent,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        'Connecting...',
                                        style: p.bodyStyle(
                                          size: ZynvoType.sm,
                                          weight: FontWeight.w700,
                                          color: p.onAccent,
                                        ),
                                      ),
                                    ],
                                  )
                                : Text(
                                    'Verify & Connect',
                                    style: p.bodyStyle(
                                      size: ZynvoType.sm,
                                      weight: FontWeight.w700,
                                      color: p.onAccent,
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
        ),
      ),
    );
  }
}
