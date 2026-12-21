import 'package:cupcake/utils/biometric_secret.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The PIN copy for biometric unlock lives in the iOS keychain item and, on
/// Android, in a biometric-bound Keystore key. Other platforms never store or
/// read it, and a build without the native side must not crash (a missing
/// implementation once closed Cupcake at its first Android launch).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('cupcake.biometric_secret');
  late List<String> calls;

  setUp(() => calls = []);
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('Linux: unsupported, no channel call, safe answers', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    messenger.setMockMethodCallHandler(channel, (final call) async {
      calls.add(call.method);
      return null;
    });
    expect(BiometricSecret.supported, isFalse);
    expect(await BiometricSecret.store('id', '1234'), isFalse);
    expect(await BiometricSecret.read('id', reason: 'r'), isNull);
    await BiometricSecret.deleteAll();
    expect(calls, isEmpty);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    test('$platform: uses the native item', () async {
      debugDefaultTargetPlatformOverride = platform;
      messenger.setMockMethodCallHandler(channel, (final call) async {
        calls.add(call.method);
        return switch (call.method) {
          'store' => true,
          'read' => '1234',
          _ => null,
        };
      });
      expect(BiometricSecret.supported, isTrue);
      expect(await BiometricSecret.store('id', '1234'), isTrue);
      expect(await BiometricSecret.read('id', reason: 'r'), '1234');
      await BiometricSecret.deleteAll();
      expect(calls, ['store', 'read', 'deleteAll']);
    });
  }

  test('a build without the native item never crashes', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    // No handler: MissingPluginException, as on the first Android build.
    expect(await BiometricSecret.store('id', '1234'), isFalse);
    expect(await BiometricSecret.read('id', reason: 'r'), isNull);
    await BiometricSecret.deleteAll();
  });
}
