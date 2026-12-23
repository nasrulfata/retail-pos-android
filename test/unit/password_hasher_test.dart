import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/core/security/password_hasher.dart';

void main() {
  group('PasswordHasher', () {
    test('hashes and verifies password with unique random salt', () {
      const secret = 'Rahasia123!';
      final hash1 = PasswordHasher.hash(secret);
      final hash2 = PasswordHasher.hash(secret);

      expect(hash1, isNot(equals(hash2)));
      expect(PasswordHasher.verify(secret, hash1), isTrue);
      expect(PasswordHasher.verify(secret, hash2), isTrue);
      expect(PasswordHasher.verify('Salah123!', hash1), isFalse);
    });

    test('hashes and verifies 6-digit PIN', () {
      const pin = '123456';
      final hash = PasswordHasher.hash(pin);

      expect(PasswordHasher.verify(pin, hash), isTrue);
      expect(PasswordHasher.verify('654321', hash), isFalse);
    });

    test('returns false for malformed or empty stored hash', () {
      expect(PasswordHasher.verify('123456', ''), isFalse);
      expect(PasswordHasher.verify('123456', 'invalid_format'), isFalse);
      expect(
        PasswordHasher.verify('', 'pbkdf2_sha256\$10000\$abc\$def'),
        isFalse,
      );
    });
  });
}
