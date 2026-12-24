import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/constants.dart';

/// Manages the 100% offline, per-device Request ID and unique unlock code
/// verification for upgrading Ducat Wallet from 10 to 20 file uploads.
class UpgradeService {
  UpgradeService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock,
              ),
            );

  final FlutterSecureStorage _storage;

  static const String _keyRequestId = 'ducat_wallet_upgrade_request_id';
  static const String _keyIsUpgraded = 'ducat_wallet_is_upgraded_20';
  static const String _idAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const String _domainPrefix = 'DUCAT_WALLET_20_V1:';

  // Secret bytes stored as ASCII codes to avoid a single plain-text literal.
  static const List<int> _secretBytes = <int>[
    68, 117, 99, 97, 116, 71, 105, 116, 97, 35,
    50, 48, 50, 54, 33, 65, 110, 107, 105, 116,
    64, 55, 75, 57, 109, 80,
  ];

  /// Returns this installation's persistent Request ID (e.g. `DW-7K4M9P`).
  Future<String> getRequestId() async {
    final String? existing = await _storage.read(key: _keyRequestId);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing.trim().toUpperCase();
    }
    final String created = _generateRequestId();
    await _storage.write(key: _keyRequestId, value: created);
    return created;
  }

  Future<bool> isUpgraded() async {
    final String? raw = await _storage.read(key: _keyIsUpgraded);
    return raw == 'true';
  }

  Future<int> getMaxFiles() async {
    final bool upgraded = await isUpgraded();
    return upgraded ? WalletConstants.upgradedMaxFiles : WalletConstants.maxFiles;
  }

  /// Verifies [inputCode] against this device's Request ID using HMAC-SHA256.
  /// Spaces, hyphens, and letter casing are ignored so manual typing is forgiving.
  Future<bool> verifyAndUnlock(String inputCode) async {
    final String normalizedInput = _normalizeCode(inputCode);
    if (normalizedInput.isEmpty) {
      return false;
    }

    final String requestId = await getRequestId();
    final String expectedCode = computeUnlockCode(requestId);
    final String normalizedExpected = _normalizeCode(expectedCode);

    if (_constantTimeEquals(normalizedInput, normalizedExpected)) {
      await _storage.write(key: _keyIsUpgraded, value: 'true');
      return true;
    }
    return false;
  }

  /// Deterministic offline code calculation shared with the owner's HTML generator.
  static String computeUnlockCode(String requestId) {
    final String normalizedId = requestId.trim().toUpperCase();
    final Hmac hmac = Hmac(sha256, _secretBytes);
    final Digest digest = hmac.convert(utf8.encode('$_domainPrefix$normalizedId'));
    final String shortHex = digest.toString().substring(0, 8).toUpperCase();
    return 'RK-${shortHex.substring(0, 4)}-${shortHex.substring(4, 8)}';
  }

  String _generateRequestId() {
    final Random random = Random.secure();
    final String suffix = List<String>.generate(
      6,
      (_) => _idAlphabet[random.nextInt(_idAlphabet.length)],
    ).join();
    return 'DW-$suffix';
  }

  String _normalizeCode(String code) {
    return code.trim().toUpperCase().replaceAll(RegExp(r'[\s\-]'), '');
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
