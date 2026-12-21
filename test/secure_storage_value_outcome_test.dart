import 'dart:io';

import 'package:cupcake/utils/filesystem.dart';
import 'package:cupcake/utils/form/flutter_secure_storage_value_outcome.dart';
import 'package:cupcake/utils/secure_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const key = "secure.wallet_password";
  const verifierKey = "FlutterSecureStorageValueOutcome._$key";

  setUp(() async {
    baseStoragePath = (await Directory.systemTemp.createTemp("cupcake-outcome-")).path;
  });

  test("a verifying screen refuses every PIN when no verifier is stored", () async {
    FlutterSecureStorage.setMockInitialValues({key: "stored-secret"});
    final unlock = FlutterSecureStorageValueOutcome(key, canWrite: false, verifyMatching: true);
    await expectLater(unlock.encode("1234"), throwsException);
    // Nothing typed there becomes the PIN.
    expect(await secureStorage.read(key: verifierKey), isNull);
    expect(await unlock.decode("1234"), isEmpty);
  });

  test("setup creates the verifier and verifying screens check against it", () async {
    FlutterSecureStorage.setMockInitialValues({});
    final setup = FlutterSecureStorageValueOutcome(key, canWrite: true, verifyMatching: true);
    await setup.encode("482913");
    expect(await secureStorage.read(key: verifierKey), isNotNull);
    final unlock = FlutterSecureStorageValueOutcome(key, canWrite: false, verifyMatching: true);
    await unlock.encode("482913");
    await expectLater(unlock.encode("000000"), throwsException);
  });
}
