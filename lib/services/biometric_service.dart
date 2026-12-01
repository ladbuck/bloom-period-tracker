import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';

/// Fingerprint / face unlock. The PIN always remains the fallback.
class BiometricService {
  BiometricService._();

  static final LocalAuthentication _auth = LocalAuthentication();

  /// True if the phone has a fingerprint or face enrolled.
  static Future<bool> available() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (e) {
      debugPrint('Bloom: biometrics unavailable: $e');
      return false;
    }
  }

  /// Shows the system fingerprint / face prompt. False if cancelled or failed.
  static Future<bool> authenticate({String reason = 'Unlock Bloom to see your cycle'}) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
        authMessages: const [
          AndroidAuthMessages(
            signInTitle: 'Unlock Bloom',
            cancelButton: 'Use PIN',
          ),
        ],
      );
    } catch (e) {
      debugPrint('Bloom: biometric unlock failed: $e');
      return false;
    }
  }
}
