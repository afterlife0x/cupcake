import Flutter
import LocalAuthentication
import Security
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "GuardianLinkInbox") {
      GuardianLinkInbox.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BiometricSecret") {
      BiometricSecret.register(with: registrar)
    }
  }

}

private final class GuardianLinkInbox: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private let channel: FlutterMethodChannel
  private var urls: [String] = []
  private var active: String?

  init(_ channel: FlutterMethodChannel) { self.channel = channel }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "cupcake.guardian.links", binaryMessenger: registrar.messenger())
    let inbox = GuardianLinkInbox(channel)
    registrar.addMethodCallDelegate(inbox, channel: channel)
    registrar.addSceneDelegate(inbox)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "hasPending": result(!urls.isEmpty)
    case "take":
      guard active == nil, !urls.isEmpty else { result(nil); return }
      active = urls.removeFirst()
      result(active)
    case "finish":
      active = nil
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func receive(_ contexts: Set<UIOpenURLContext>) -> Bool {
    var handled = false
    for context in contexts where context.url.scheme == "cupcake-guardian" {
      handled = true
      let value = context.url.absoluteString
      if value.utf8.count <= 2200, urls.count < 8, value != active, !urls.contains(value) {
        urls.append(value)
      }
    }
    if handled { channel.invokeMethod("ready", arguments: nil) }
    return handled
  }

  func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
             options connectionOptions: UIScene.ConnectionOptions?) -> Bool {
    receive(connectionOptions?.urlContexts ?? [])
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    receive(URLContexts)
  }

}

/// The PIN kept for biometric unlock, in a keychain item only Face ID or
/// Touch ID can read: the system shows the prompt and returns the value only
/// after it succeeds. The item needs the current enrollment
/// (`.biometryCurrentSet`: a new face or finger invalidates it) and a
/// passcode, and never leaves this device.
private final class BiometricSecret: NSObject, FlutterPlugin {
  private static let service = "cupcake.biometric"
  private let queue = DispatchQueue(label: "cupcake.biometric")

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "cupcake.biometric_secret", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(BiometricSecret(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "store":
      guard let id = arguments?["id"] as? String, let value = arguments?["value"] as? String else {
        return result(FlutterError(code: "argument", message: nil, details: nil))
      }
      queue.async {
        let stored = Self.store(id: id, value: value)
        DispatchQueue.main.async { result(stored) }
      }
    case "read":
      guard let id = arguments?["id"] as? String else {
        return result(FlutterError(code: "argument", message: nil, details: nil))
      }
      let reason = arguments?["reason"] as? String ?? "Unlock"
      queue.async {
        let value = Self.read(id: id, reason: reason)
        DispatchQueue.main.async { result(value) }
      }
    case "deleteAll":
      queue.async {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: Self.service] as CFDictionary)
        DispatchQueue.main.async { result(nil) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func query(_ id: String) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword,
     kSecAttrService as String: service,
     kSecAttrAccount as String: id]
  }

  private static func store(id: String, value: String) -> Bool {
    SecItemDelete(query(id) as CFDictionary)
    guard let access = SecAccessControlCreateWithFlags(
      nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil) else { return false }
    var item = query(id)
    item[kSecValueData as String] = Data(value.utf8)
    item[kSecAttrAccessControl as String] = access
    return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
  }

  /// Blocks this queue while the system shows the prompt.
  private static func read(id: String, reason: String) -> String? {
    let context = LAContext()
    context.localizedReason = reason
    var item = query(id)
    item[kSecReturnData as String] = true
    item[kSecMatchLimit as String] = kSecMatchLimitOne
    item[kSecUseAuthenticationContext as String] = context
    var data: CFTypeRef?
    let status = SecItemCopyMatching(item as CFDictionary, &data)
    context.invalidate()
    guard status == errSecSuccess, let bytes = data as? Data else { return nil }
    return String(data: bytes, encoding: .utf8)
  }
}
