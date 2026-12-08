import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// Wraps local_auth for optional biometric unlock. Degrades gracefully where the
/// platform has no biometric hardware (desktop/web) — the app simply hides the option.
class Biometric {
  final LocalAuthentication _auth = LocalAuthentication();

  Future<bool> get isAvailable async {
    if (kIsWeb) return false;
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported && canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Authenticate to sign in to AI-DP',
        options: const AuthenticationOptions(
            biometricOnly: false, stickyAuth: true),
      );
    } catch (_) {
      return false;
    }
  }
}
