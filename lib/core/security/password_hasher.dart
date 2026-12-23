import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Cryptographic password and PIN hasher using PBKDF2-HMAC-SHA256
/// with a per-credential random 16-byte salt.
///
/// Stored format: `pbkdf2_sha256$<iterations>$<base64Salt>$<base64Hash>`
abstract final class PasswordHasher {
  static const String _algorithm = 'pbkdf2_sha256';
  static const int _iterations = 10000;
  static const int _saltLength = 16;
  static const int _keyLength = 32;

  static String hash(String secret) {
    if (secret.isEmpty) {
      throw ArgumentError.value(secret, 'secret', 'Secret must not be empty');
    }
    final salt = _generateSalt(_saltLength);
    final derived = _pbkdf2(
      password: utf8.encode(secret),
      salt: salt,
      iterations: _iterations,
      keyLength: _keyLength,
    );
    return '$_algorithm\$$_iterations\$${base64Encode(salt)}\$${base64Encode(derived)}';
  }

  static bool verify(String secret, String storedHash) {
    if (secret.isEmpty || storedHash.isEmpty) {
      return false;
    }
    final parts = storedHash.split('\$');
    if (parts.length != 4 || parts[0] != _algorithm) {
      return false;
    }
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations <= 0) {
      return false;
    }
    try {
      final salt = base64Decode(parts[2]);
      final expected = base64Decode(parts[3]);
      final actual = _pbkdf2(
        password: utf8.encode(secret),
        salt: salt,
        iterations: iterations,
        keyLength: expected.length,
      );
      return _constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  static Uint8List _generateSalt(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  static Uint8List _pbkdf2({
    required List<int> password,
    required List<int> salt,
    required int iterations,
    required int keyLength,
  }) {
    final hmac = Hmac(sha256, password);
    const hashLength = 32;
    final numBlocks = (keyLength / hashLength).ceil();
    final output = BytesBuilder();

    for (var block = 1; block <= numBlocks; block++) {
      final blockBytes = Uint8List(4)
        ..buffer.asByteData().setUint32(0, block, Endian.big);
      var u = hmac.convert([...salt, ...blockBytes]).bytes;
      final t = Uint8List.fromList(u);

      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      output.add(t);
    }

    return Uint8List.fromList(output.toBytes().take(keyLength).toList());
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
