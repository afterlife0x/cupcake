import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cupcake/utils/config.dart';
import 'package:cupcake/utils/form/abstract_value_outcome.dart';
import 'package:cupcake/utils/pin_verifier.dart';
import 'package:cupcake/utils/secure_storage.dart';

class FlutterSecureStorageValueOutcome implements ValueOutcome {
  FlutterSecureStorageValueOutcome(
    this.key, {
    required this.canWrite,
    required this.verifyMatching,
  });

  final String key;
  final bool canWrite;
  final bool verifyMatching;

  String get _verifierKey => "FlutterSecureStorageValueOutcome._$key";

  /// The input [encode] just verified, as a digest: [decode] right after
  /// does not run the slow hash again.
  static String? _justVerified;

  String _token(final String input) => sha256.convert(utf8.encode("$key\u0000$input")).toString();

  /// Checks [input] against the stored verifier (see [PinVerifier]),
  /// replacing a verifier of an earlier version once it matched.
  Future<bool> _matches(final String input, final String stored) async {
    if (_justVerified == _token(input)) return true;
    if (!PinVerifier.verify(stored, input)) return false;
    if (PinVerifier.needsUpgrade(stored)) {
      await secureStorage.write(key: _verifierKey, value: PinVerifier.create(input));
    }
    _justVerified = _token(input);
    return true;
  }

  @override
  Future<void> encode(final String input) async {
    var valInput = await secureStorage.read(key: _verifierKey);
    if (valInput == null) {
      // Only setup may create the verifier. On a screen that verifies, a
      // missing verifier means incomplete stored state: accepting the input
      // would make whatever was typed the new PIN.
      if (!canWrite) {
        if (CupcakeConfig.instance.debug) {
          throw Exception("DEBUG_ONLY: no verifier stored for $key");
        }
        throw Exception("Invalid password");
      }
      // The PIN itself is never stored: only a salted, slow hash of it.
      valInput = PinVerifier.create(input);
      await secureStorage.write(key: _verifierKey, value: valInput);
      _justVerified = _token(input);
    }
    if (verifyMatching && !await _matches(input, valInput)) {
      if (CupcakeConfig.instance.debug) {
        throw Exception("Input doesn't match the secure element value");
      }
      throw Exception("Invalid password");
    }

    final input_ = await secureStorage.read(key: key);
    // Do not update secret if it is already set.
    if (input_ != null) {
      return;
    }
    if (!canWrite) {
      if (CupcakeConfig.instance.debug) {
        throw Exception(
          "DEBUG_ONLY: canWrite is false but we tried to flush the value",
        );
      }
      return;
    }
    final random = Random.secure();
    final values = List<int>.generate(64, (final i) => random.nextInt(256));
    final pass = base64Url.encode(values);
    await secureStorage.write(key: key, value: pass);
    return;
  }

  @override
  Future<String> decode(final String output) async {
    final valInput = await secureStorage.read(key: _verifierKey);
    if (verifyMatching && (valInput == null || !await _matches(output, valInput))) {
      return "";
      // NOTE: Fallback to user input if the secure element value is not matching.
      // throw Exception("Input doesn't match the secure element value for $key ($valInput != $sha512Hash)");
    }
    final input = await secureStorage.read(key: key);
    if (input == null) {
      throw Exception("no secure storage $key found");
    }
    return "$input/$output";
  }

  @override
  String get uniqueId => key;
}
