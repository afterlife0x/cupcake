import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:cupcake/utils/pin_verifier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a PIN is kept only as a salted, slow hash', () {
    final stored = PinVerifier.create('482913');
    expect(stored, isNot(contains('482913')));
    expect(stored, startsWith('pbkdf2-sha512\$${PinVerifier.iterations}\$'));
    expect(PinVerifier.verify(stored, '482913'), isTrue);
    expect(PinVerifier.verify(stored, '482914'), isFalse);
    expect(PinVerifier.needsUpgrade(stored), isFalse);
    // A new salt every time: equal PINs do not give equal verifiers.
    expect(PinVerifier.create('482913'), isNot(stored));
  });

  test('the unsalted hash of earlier versions is accepted once, to upgrade it', () {
    final legacy = sha512.convert(utf8.encode('1111')).toString();
    expect(PinVerifier.verify(legacy, '1111'), isTrue);
    expect(PinVerifier.verify(legacy, '1112'), isFalse);
    expect(PinVerifier.needsUpgrade(legacy), isTrue);
  });

  test('a damaged verifier never matches', () {
    for (final stored in [
      '',
      'pbkdf2-sha512',
      'pbkdf2-sha512\$0\$AAAA\$AAAA',
      'pbkdf2-sha512\$120000\$not base64!\$AAAA',
      'pbkdf2-sha512\$99999999999\$AAAA\$AAAA',
      '1111',
    ]) {
      expect(PinVerifier.verify(stored, '1111'), isFalse, reason: stored);
    }
  });
}
