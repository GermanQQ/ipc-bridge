import Flutter
import UIKit
import Security

/// iOS-частина мосту Dart ↔ native.
///
/// На iOS між застосунками немає Broadcast, Service чи Binder: кожен застосунок живе
/// у своїй пісочниці, а у фоні його процес призупиняється. Apple дозволяє лише:
///  • URL schemes / Universal Links — відкрити інший застосунок і передати параметри;
///  • App Groups — спільний контейнер (файли, UserDefaults) для застосунків одного Team ID;
///  • Keychain sharing — спільна access group у Keychain;
///  • Darwin notifications — системний сигнал між процесами, без даних.
public class IpcBridgePlugin: NSObject, FlutterPlugin, FlutterStreamHandler {

  private var sink: FlutterEventSink?
  private var buffer: [[String: Any]] = []
  private var observedNames = Set<String>()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = IpcBridgePlugin()
    let methods = FlutterMethodChannel(name: "ipc_bridge/methods", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: methods)
    let events = FlutterEventChannel(name: "ipc_bridge/events", binaryMessenger: registrar.messenger())
    events.setStreamHandler(instance)
  }

  // MARK: - EventChannel

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    buffer.forEach { events($0) }
    buffer.removeAll()
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  func emit(_ type: String, _ data: [String: Any] = [:]) {
    var payload = data
    payload["type"] = type
    DispatchQueue.main.async {
      if let sink = self.sink { sink(payload) } else { self.buffer.append(payload) }
    }
  }

  // MARK: - MethodChannel

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let str: (String) -> String = { args[$0] as? String ?? "" }

    switch call.method {
    case "pid":
      result(Int(ProcessInfo.processInfo.processIdentifier))

    // ───────────── Відкрити інший застосунок ─────────────
    case "canOpenUrl":
      // Повертає true лише для схем, перелічених у LSApplicationQueriesSchemes (Info.plist).
      guard let url = URL(string: str("url")) else { return result(false) }
      result(UIApplication.shared.canOpenURL(url))

    case "openUrl":
      guard let url = URL(string: str("url")) else { return result(false) }
      UIApplication.shared.open(url, options: [:]) { ok in result(ok) }

    case "launchApp":
      result(FlutterError(
        code: "UNSUPPORTED",
        message: "На iOS немає публічного API, щоб запустити застосунок за bundle id. Лише URL scheme або Universal Link.",
        details: nil))

    // ───────────── App Groups ─────────────
    case "appGroupWrite":
      appGroupWrite(key: str("key"), value: str("value"), result: result)

    case "appGroupRead":
      appGroupRead(key: str("key"), result: result)

    // ───────────── Darwin notifications ─────────────
    case "postDarwinNotification":
      CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        CFNotificationName(str("name") as CFString),
        nil, nil, true)
      result(nil)

    case "observeDarwinNotification":
      observeDarwin(str("name"))
      result(nil)

    // ───────────── Keychain sharing ─────────────
    case "keychainWrite":
      keychainWrite(key: str("key"), value: str("value"), result: result)

    case "keychainRead":
      keychainRead(key: str("key"), result: result)

    case "keychainAccessGroup":
      result(keychainGroup ?? "(не задано, буде використано групу за замовчуванням)")

    default:
      // Android-only методи (broadcast, Messenger, AIDL) на iOS просто не існують.
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - App Groups

  /// Ідентифікатор групи береться з Info.plist (ключ IpcAppGroupId), а дозвіл на нього —
  /// з entitlement com.apple.security.application-groups.
  private var appGroupId: String {
    Bundle.main.object(forInfoDictionaryKey: "IpcAppGroupId") as? String ?? "group.com.ipcdemo.shared"
  }

  private func sharedFileURL() -> URL? {
    // nil означає: entitlement для цієї групи відсутній.
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: appGroupId)?
      .appendingPathComponent("shared_message.txt")
  }

  private func noAppGroupError() -> FlutterError {
    FlutterError(
      code: "NO_APP_GROUP",
      message: "Контейнер групи \(appGroupId) недоступний. Перевірте capability App Groups у Signing & Capabilities.",
      details: nil)
  }

  private func appGroupWrite(key: String, value: String, result: FlutterResult) {
    guard let file = sharedFileURL() else { return result(noAppGroupError()) }
    UserDefaults(suiteName: appGroupId)?.set(value, forKey: key)
    do {
      try value.write(to: file, atomically: true, encoding: .utf8)
      result(file.path)
    } catch {
      result(FlutterError(code: "IO", message: error.localizedDescription, details: nil))
    }
  }

  private func appGroupRead(key: String, result: FlutterResult) {
    guard let file = sharedFileURL() else { return result(noAppGroupError()) }
    let fromDefaults = UserDefaults(suiteName: appGroupId)?.string(forKey: key)
    let fromFile = try? String(contentsOf: file, encoding: .utf8)
    result(["userDefaults": fromDefaults as Any, "file": fromFile as Any])
  }

  // MARK: - Darwin notifications

  private func observeDarwin(_ name: String) {
    guard !name.isEmpty, !observedNames.contains(name) else { return }
    observedNames.insert(name)
    // C-callback не може захоплювати контекст, тому передаємо self як «сирий» вказівник.
    let observer = Unmanaged.passUnretained(self).toOpaque()
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(),
      observer,
      { _, observer, name, _, _ in
        guard let observer = observer, let name = name else { return }
        let plugin = Unmanaged<IpcBridgePlugin>.fromOpaque(observer).takeUnretainedValue()
        plugin.emit("darwin_notification", ["name": name.rawValue as String])
      },
      name as CFString,
      nil,
      .deliverImmediately)
  }

  // MARK: - Keychain sharing

  private let keychainService = "com.ipcdemo.shared"

  /// Значення з Info.plist: $(AppIdentifierPrefix)com.ipcdemo.shared → «TEAMID.com.ipcdemo.shared».
  /// Та сама група має бути в entitlement keychain-access-groups обох застосунків.
  private var keychainGroup: String? {
    guard let g = Bundle.main.object(forInfoDictionaryKey: "IpcKeychainGroup") as? String, !g.isEmpty else { return nil }
    return g
  }

  private func baseQuery(_ key: String) -> [String: Any] {
    var q: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: keychainService,
      kSecAttrAccount as String: key,
    ]
    if let group = keychainGroup { q[kSecAttrAccessGroup as String] = group }
    return q
  }

  private func keychainWrite(key: String, value: String, result: FlutterResult) {
    let query = baseQuery(key)
    SecItemDelete(query as CFDictionary)
    var add = query
    add[kSecValueData as String] = Data(value.utf8)
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    let status = SecItemAdd(add as CFDictionary, nil)
    status == errSecSuccess ? result(keychainGroup ?? "default group") : result(keychainError(status))
  }

  private func keychainRead(key: String, result: FlutterResult) {
    var query = baseQuery(key)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    switch status {
    case errSecSuccess:
      result((item as? Data).flatMap { String(data: $0, encoding: .utf8) })
    case errSecItemNotFound:
      result(nil)
    default:
      result(keychainError(status))
    }
  }

  private func keychainError(_ status: OSStatus) -> FlutterError {
    let text = (SecCopyErrorMessageString(status, nil) as String?) ?? "OSStatus \(status)"
    let hint = status == errSecMissingEntitlement
      ? "Немає entitlement keychain-access-groups для \(keychainGroup ?? "-")"
      : nil
    return FlutterError(code: "KEYCHAIN_\(status)", message: text, details: hint)
  }
}
