import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// How a PIN or password is checked without keeping it: a salted, slow hash.
///
/// PBKDF2-HMAC-SHA512 with [iterations] iterations and a random 16-byte salt,
/// as Cake Wallet protects its own backups. Stored as
/// `pbkdf2-sha512$<iterations>$<salt, base64>$<hash, base64>`.
///
/// Earlier versions kept an unsalted SHA-512 of the PIN: for a few digits,
/// that is as good as the PIN itself. [verify] still accepts it once, and
/// [needsUpgrade] tells the caller to replace it with [create].
///
/// A short PIN cannot be made strong by any hash: what keeps it is the
/// keychain item, on this device only. The hash only ensures the PIN itself
/// is never written anywhere.
abstract final class PinVerifier {
  static const iterations = 120000;
  static const _prefix = 'pbkdf2-sha512';
  static const _saltLength = 16;

  static String create(final String pin) {
    final random = Random.secure();
    final salt = Uint8List.fromList(List.generate(_saltLength, (final _) => random.nextInt(256)));
    final hash = _pbkdf2(utf8.encode(pin), salt, iterations);
    return '$_prefix\$$iterations\$${base64.encode(salt)}\$${base64.encode(hash)}';
  }

  static bool verify(final String stored, final String pin) {
    final parts = stored.split(r'$');
    if (parts.length == 4 && parts[0] == _prefix) {
      final count = int.tryParse(parts[1]);
      if (count == null || count < 1 || count > 10000000) return false;
      final Uint8List salt, expected;
      try {
        salt = base64.decode(parts[2]);
        expected = base64.decode(parts[3]);
      } on FormatException {
        return false;
      }
      return _equal(_pbkdf2(utf8.encode(pin), salt, count), expected);
    }
    // The unsalted SHA-512 of earlier versions, in hex.
    if (RegExp(r'^[0-9a-f]{128}$').hasMatch(stored)) {
      return _equal(utf8.encode(sha512.convert(utf8.encode(pin)).toString()), utf8.encode(stored));
    }
    return false;
  }

  static bool needsUpgrade(final String stored) => !stored.startsWith('$_prefix\$');

  /// PBKDF2 (RFC 8018), one block: the 64-byte SHA-512 output.
  static Uint8List _pbkdf2(final List<int> password, final List<int> salt, final int count) {
    final mac = Hmac(sha512, password);
    var block = mac.convert([...salt, 0, 0, 0, 1]).bytes;
    final sum = Uint8List.fromList(block);
    for (var i = 1; i < count; i++) {
      block = mac.convert(block).bytes;
      for (var j = 0; j < sum.length; j++) {
        sum[j] ^= block[j];
      }
    }
    return sum;
  }

  static bool _equal(final List<int> a, final List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}
