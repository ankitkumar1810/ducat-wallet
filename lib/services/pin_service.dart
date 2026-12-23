import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/constants.dart';

class PinVerificationResult {
  const PinVerificationResult({
    required this.success,
    required this.remainingAttempts,
    required this.lockoutSecondsLeft,
  });

  final bool success;
  final int remainingAttempts;
  final int lockoutSecondsLeft;

  bool get isLockedOut => lockoutSecondsLeft > 0;
}

class PinService {
  PinService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock,
              ),
            );

  final FlutterSecureStorage _storage;

  static const String _keyPinHash = 'ducat_wallet_pin_hash';
  static const String _keyPinSalt = 'ducat_wallet_pin_salt';
  static const String _keyFailedAttempts = 'ducat_wallet_pin_failed_attempts';
  static const String _keyLockoutUntilMs = 'ducat_wallet_pin_lockout_until_ms';
  static const String _keyAutoLockEnabled = 'ducat_wallet_auto_lock_enabled';

  Future<bool> hasPin() async {
    final String? hash = await _storage.read(key: _keyPinHash);
    final String? salt = await _storage.read(key: _keyPinSalt);
    return hash != null && hash.isNotEmpty && salt != null && salt.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    _validatePinFormat(pin);
    final String salt = _generateSaltHex(16);
    final String hash = _hashPin(pin, salt);
    await _storage.write(key: _keyPinSalt, value: salt);
    await _storage.write(key: _keyPinHash, value: hash);
    await _resetAttempts();
  }

  Future<PinVerificationResult> verifyPin(String pin) async {
    final int lockLeft = await getLockoutSecondsRemaining();
    if (lockLeft > 0) {
      return PinVerificationResult(
        success: false,
        remainingAttempts: 0,
        lockoutSecondsLeft: lockLeft,
      );
    }

    final String? storedHash = await _storage.read(key: _keyPinHash);
    final String? storedSalt = await _storage.read(key: _keyPinSalt);
    if (storedHash == null || storedSalt == null) {
      return const PinVerificationResult(
        success: false,
        remainingAttempts: WalletConstants.maxPinAttempts,
        lockoutSecondsLeft: 0,
      );
    }

    final String candidateHash = _hashPin(pin, storedSalt);
    if (_constantTimeEquals(candidateHash, storedHash)) {
      await _resetAttempts();
      return const PinVerificationResult(
        success: true,
        remainingAttempts: WalletConstants.maxPinAttempts,
        lockoutSecondsLeft: 0,
      );
    }

    final int attempts = await _getFailedAttempts() + 1;
    if (attempts >= WalletConstants.maxPinAttempts) {
      final int lockoutUntil = DateTime.now()
          .add(const Duration(seconds: WalletConstants.lockoutSeconds))
          .millisecondsSinceEpoch;
      await _storage.write(key: _keyFailedAttempts, value: '0');
      await _storage.write(
        key: _keyLockoutUntilMs,
        value: lockoutUntil.toString(),
      );
      return const PinVerificationResult(
        success: false,
        remainingAttempts: 0,
        lockoutSecondsLeft: WalletConstants.lockoutSeconds,
      );
    }

    await _storage.write(key: _keyFailedAttempts, value: attempts.toString());
    return PinVerificationResult(
      success: false,
      remainingAttempts: WalletConstants.maxPinAttempts - attempts,
      lockoutSecondsLeft: 0,
    );
  }

  Future<int> getLockoutSecondsRemaining() async {
    final String? raw = await _storage.read(key: _keyLockoutUntilMs);
    if (raw == null || raw.isEmpty) {
      return 0;
    }
    final int? untilMs = int.tryParse(raw);
    if (untilMs == null) {
      return 0;
    }
    final int diffMs = untilMs - DateTime.now().millisecondsSinceEpoch;
    if (diffMs <= 0) {
      await _storage.delete(key: _keyLockoutUntilMs);
      return 0;
    }
    return (diffMs / 1000).ceil();
  }

  Future<bool> isAutoLockEnabled() async {
    final String? raw = await _storage.read(key: _keyAutoLockEnabled);
    if (raw == null) {
      return true;
    }
    return raw == 'true';
  }

  Future<void> setAutoLockEnabled(bool enabled) async {
    await _storage.write(
      key: _keyAutoLockEnabled,
      value: enabled ? 'true' : 'false',
    );
  }

  Future<void> clearPinData() async {
    await _storage.delete(key: _keyPinHash);
    await _storage.delete(key: _keyPinSalt);
    await _storage.delete(key: _keyFailedAttempts);
    await _storage.delete(key: _keyLockoutUntilMs);
  }

  Future<int> _getFailedAttempts() async {
    final String? raw = await _storage.read(key: _keyFailedAttempts);
    return int.tryParse(raw ?? '') ?? 0;
  }

  Future<void> _resetAttempts() async {
    await _storage.delete(key: _keyFailedAttempts);
    await _storage.delete(key: _keyLockoutUntilMs);
  }

  void _validatePinFormat(String pin) {
    final bool valid =
        RegExp('^\\d{${WalletConstants.pinLength}}\$').hasMatch(pin);
    if (!valid) {
      throw ArgumentError(
        'PIN must be exactly ${WalletConstants.pinLength} digits.',
      );
    }
  }

  String _generateSaltHex(int byteLength) {
    final Random random = Random.secure();
    final List<int> bytes = List<int>.generate(
      byteLength,
      (_) => random.nextInt(256),
    );
    return bytes
        .map((int b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  String _hashPin(String pin, String salt) {
    // Multiple rounds of SHA-256 strengthen resistance against offline guessing.
    String digest = sha256.convert(utf8.encode('$salt:$pin')).toString();
    for (int i = 0; i < 500; i++) {
      digest = sha256.convert(utf8.encode('$salt:$digest:$pin')).toString();
    }
    return digest;
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) {
      return false;
    }
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
