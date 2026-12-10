import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class BiometricCredential {
  const BiometricCredential({required this.email, required this.token});
  final String email;
  final String token;
}

class BiometricAuthService {
  BiometricAuthService(this._storage, this._localAuth);

  static const _keyRememberedEmail = 'saic_remembered_email';
  static const _keyBioEmail = 'saic_bio_email';
  static const _keyBioToken = 'saic_bio_token';

  final FlutterSecureStorage _storage;
  final LocalAuthentication _localAuth;

  Future<bool> isBiometricAvailable() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported && canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({required String reason}) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }

  Future<String?> readRememberedEmail() async {
    try {
      return await _storage.read(key: _keyRememberedEmail);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveRememberedEmail(String? email) async {
    try {
      if (email == null || email.trim().isEmpty) {
        await _storage.delete(key: _keyRememberedEmail);
      } else {
        await _storage.write(key: _keyRememberedEmail, value: email.trim());
      }
    } catch (_) {
      // Ignore in headless widget tests
    }
  }

  Future<BiometricCredential?> readBiometricCredential() async {
    try {
      final email = await _storage.read(key: _keyBioEmail);
      final token = await _storage.read(key: _keyBioToken);
      if (email == null || email.isEmpty || token == null || token.isEmpty) {
        return null;
      }
      return BiometricCredential(email: email, token: token);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveBiometricCredential({
    required String email,
    required String token,
  }) async {
    try {
      await _storage.write(key: _keyBioEmail, value: email.trim());
      await _storage.write(key: _keyBioToken, value: token.trim());
    } catch (_) {
      // Ignore in headless widget tests
    }
  }

  Future<void> clearBiometricCredential() async {
    try {
      await _storage.delete(key: _keyBioEmail);
      await _storage.delete(key: _keyBioToken);
    } catch (_) {
      // Ignore in headless widget tests
    }
  }
}

final biometricAuthServiceProvider = Provider<BiometricAuthService>((ref) {
  return BiometricAuthService(
    const FlutterSecureStorage(),
    LocalAuthentication(),
  );
});
