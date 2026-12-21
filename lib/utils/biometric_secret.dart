import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A value only Face ID or Touch ID can read: the PIN kept for biometric
/// unlock. The keychain item requires the current biometric enrollment
/// (`.biometryCurrentSet`) and stays on this device, so the system, not the
/// app, decides when it can be read, and enrolling another face or finger
/// invalidates it. Earlier versions kept this copy as a plain secure-storage
/// entry (`UI.<id>`), readable without any prompt; [migrate] moves it.
///
/// iOS keeps it in the keychain (AppDelegate.swift); Android 11+ in an Android
/// Keystore key that needs a class 3 biometric for every use and is invalidated
/// by a new enrollment (BiometricSecretStore.kt). Elsewhere biometric unlock is
/// unavailable: nothing is stored, nothing can be read, and the PIN is typed,
/// instead of keeping a copy without the biometric guarantee.
abstract final class BiometricSecret {
  static const _channel = MethodChannel('cupcake.biometric_secret');

  /// Whether this platform has the native biometric item.
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// False when the device has no biometrics enrolled or no passcode, or the
  /// platform has no native item.
  static Future<bool> store(final String id, final String value) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('store', {'id': id, 'value': value}) ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Shows the system's Face ID or Touch ID prompt. Null if the user
  /// cancelled, failed, nothing is stored, or the platform has no native item.
  static Future<String?> read(final String id, {required final String reason}) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<String>('read', {'id': id, 'reason': reason});
    } on MissingPluginException {
      return null;
    }
  }

  /// Nothing to delete where nothing can be stored.
  static Future<void> deleteAll() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('deleteAll');
    } on MissingPluginException {
      // No native item on this build.
    }
  }
}
