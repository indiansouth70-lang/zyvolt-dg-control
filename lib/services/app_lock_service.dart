import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Optional biometric / device PIN app lock persisted in encrypted storage.
class AppLockService extends ChangeNotifier {
  static const String _prefEnabled = 'zynvo_app_lock_enabled';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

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
    bool enabled = false;
    try {
      final stored = await _secureStorage.read(key: _prefEnabled);
      if (stored != null) {
        enabled = stored == 'true';
      } else {
        // One-time migration from legacy plaintext SharedPreferences flag.
        final prefs = await SharedPreferences.getInstance();
        if (prefs.containsKey(_prefEnabled)) {
          enabled = prefs.getBool(_prefEnabled) ?? false;
          await _secureStorage.write(
            key: _prefEnabled,
            value: enabled ? 'true' : 'false',
          );
          await prefs.remove(_prefEnabled);
        }
      }
    } catch (_) {
      enabled = false;
    }
    _enabled = enabled;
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

    try {
      await _secureStorage.write(
        key: _prefEnabled,
        value: next ? 'true' : 'false',
      );
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(_prefEnabled)) {
        await prefs.remove(_prefEnabled);
      }
    } catch (_) {
      return false;
    }
    _enabled = next;
    _unlocked = true;
    notifyListeners();
    return true;
  }
}
