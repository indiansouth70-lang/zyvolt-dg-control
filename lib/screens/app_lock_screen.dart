import 'package:flutter/material.dart';

import '../services/app_lock_service.dart';
import '../theme/zynvo_theme.dart';
import '../utils/haptics.dart';
import '../widgets/zynvo_brand_widgets.dart';

/// Security lock screen shown when optional biometric/device PIN app lock is active.
class AppLockScreen extends StatefulWidget {
  final AppLockService appLock;

  const AppLockScreen({super.key, required this.appLock});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _promptUnlock());
  }

  Future<void> _promptUnlock() async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.appLock.authenticate();
    if (!mounted) return;
    if (ok) {
      ZynvoHaptics.heavy();
    } else {
      ZynvoHaptics.error();
      setState(() {
        _error = 'Authentication cancelled or failed';
      });
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);

    return Scaffold(
      backgroundColor: p.bg,
      body: ZynvoAmbientBackground(
        child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFF121316),
                  borderRadius: BorderRadius.circular(ZynvoRadius.card),
                  border: Border.all(color: p.borderStrong),
                ),
                child: Center(
                  child: ZynvoLogoMark(
                    size: 38,
                    primary: const Color(0xFFF8FAFC),
                    accent: p.accent,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'ZYNVO Locked',
                style: p.displayStyle(size: ZynvoType.lg, weight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Verify fingerprint, face, or phone PIN to access generator controls.',
                textAlign: TextAlign.center,
                style: p.bodyStyle(size: ZynvoType.sm, color: p.muted),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: p.bodyStyle(size: ZynvoType.xs, color: p.danger),
                ),
              ],
              const SizedBox(height: 28),
              GestureDetector(
                onTap: _busy
                    ? null
                    : () {
                        ZynvoHaptics.tap();
                        _promptUnlock();
                      },
                child: Container(
                  width: double.infinity,
                  height: 50,
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(ZynvoRadius.control),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_busy)
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: p.onAccent,
                          ),
                        )
                      else
                        Icon(
                          Icons.fingerprint_rounded,
                          size: 20,
                          color: p.onAccent,
                        ),
                      const SizedBox(width: 8),
                      Text(
                        _busy ? 'Verifying...' : 'Unlock App',
                        style: p.bodyStyle(
                          size: ZynvoType.sm,
                          weight: FontWeight.w700,
                          color: p.onAccent,
                        ),
                      ),
                    ],
                  ),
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
