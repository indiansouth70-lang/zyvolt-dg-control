import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Optional biometric / device PIN app lock persisted across launches.
class AppLockService extends ChangeNotifier {
  static const String _prefEnabled = 'zynvo_app_lock_enabled';

  final LocalAuthentication _auth = LocalAuthentication();

  bool _loaded = false;
  bool get loaded => _loaded;

  bool _enabled = false;
  bool get enabled => _enabled;

  bool _unlocked = true;
  bool get unlocked => _unlocked;

  AppLockService() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_prefEnabled) ?? false;
    _unlocked = !_enabled;
    _loaded = true;
    notifyListeners();
  }

  void lockIfEnabled() {
    if (_enabled && _unlocked) {
      _unlocked = false;
      notifyListeners();
    }
  }

  Future<bool> isDeviceAuthSupported() async {
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({String reason = 'Unlock ZYNVO DG Control'}) async {
    try {
      final supported = await isDeviceAuthSupported();
      if (!supported) return false;
      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
      if (ok) {
        _unlocked = true;
        notifyListeners();
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setEnabled(bool next) async {
    if (next == _enabled) return true;

    final verified = await authenticate(
      reason: next
          ? 'Verify identity to enable App Lock'
          : 'Verify identity to disable App Lock',
    );
    if (!verified) return false;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefEnabled, next);
    _enabled = next;
    _unlocked = true;
    notifyListeners();
    return true;
  }
}
