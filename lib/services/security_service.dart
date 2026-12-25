import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Database key, PIN and biometric unlock.
class SecurityService {
  SecurityService._();
  static final instance = SecurityService._();

  static const _dbKey = 'db_key', _pinHash = 'pin_hash', _pinSalt = 'pin_salt';

  final _storage = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
  final _auth = LocalAuthentication();

  String _randomHex(int bytes) {
    final r = Random.secure();
    return List.generate(bytes, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  /// Random 256-bit database key, created on first launch and kept in the Keychain / Keystore.
  Future<String> databaseKey() async {
    var k = await _storage.read(key: _dbKey);
    if (k == null || k.isEmpty) {
      k = _randomHex(32);
      await _storage.write(key: _dbKey, value: k);
    }
    return k;
  }

  Future<bool> hasPin() async => (await _storage.read(key: _pinHash)) != null;

  String _hash(String salt, String pin) => sha256.convert(utf8.encode('$salt:$pin')).toString();

  Future<void> setPin(String pin) async {
    final salt = _randomHex(16);
    await _storage.write(key: _pinSalt, value: salt);
    await _storage.write(key: _pinHash, value: _hash(salt, pin));
  }

  Future<void> clearPin() async {
    await _storage.delete(key: _pinHash);
    await _storage.delete(key: _pinSalt);
  }

  Future<bool> verifyPin(String pin) async {
    final salt = await _storage.read(key: _pinSalt);
    final hash = await _storage.read(key: _pinHash);
    if (salt == null || hash == null) return false;
    return _hash(salt, pin) == hash;
  }

  Future<bool> canUseBiometrics() async {
    try {
      return await _auth.canCheckBiometrics && await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateBiometric() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock Life Manager',
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
    } catch (_) {
      return false;
    }
  }
}
