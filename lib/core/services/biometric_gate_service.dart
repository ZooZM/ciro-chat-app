import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:injectable/injectable.dart';
import 'package:local_auth/local_auth.dart';

enum BiometricResult { passed, cancelled, unavailable }

/// Confirms money moves and settings saves with the device's own unlock
/// method (spec FR-014). The passcode is allowed as a fallback, so a device
/// without Face ID / Touch ID still confirms. `unavailable` means the device
/// has no screen lock at all, so nothing could be confirmed.
@lazySingleton
class BiometricGateService {
  BiometricGateService(this._auth);

  final LocalAuthentication _auth;

  Future<BiometricResult> confirm(String localizedReason) async {
    try {
      if (!await _auth.isDeviceSupported()) return BiometricResult.unavailable;
      final passed = await _auth.authenticate(
        localizedReason: localizedReason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
      return passed ? BiometricResult.passed : BiometricResult.cancelled;
    } on LocalAuthException catch (e) {
      debugPrint('[BiometricGate] ${e.code.name}: ${e.description}');
      switch (e.code) {
        case LocalAuthExceptionCode.noCredentialsSet:
        case LocalAuthExceptionCode.noBiometricHardware:
        case LocalAuthExceptionCode.uiUnavailable:
          return BiometricResult.unavailable;
        default:
          return BiometricResult.cancelled;
      }
    } on PlatformException catch (e) {
      debugPrint('[BiometricGate] platform error: ${e.code}');
      return BiometricResult.cancelled;
    }
  }
}

@module
abstract class LocalAuthModule {
  @lazySingleton
  LocalAuthentication get localAuthentication => LocalAuthentication();
}
