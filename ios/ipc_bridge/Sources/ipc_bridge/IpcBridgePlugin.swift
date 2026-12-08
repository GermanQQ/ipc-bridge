import Flutter
import UIKit

/// iOS-частина мосту Dart ↔ native.
///
/// На iOS між застосунками немає Broadcast, Service чи Binder: кожен застосунок живе
/// у своїй пісочниці, а у фоні його процес призупиняється. Apple дозволяє лише:
///  • URL schemes / Universal Links — відкрити інший застосунок і передати параметри;
///  • App Groups — спільний контейнер (файли, UserDefaults) для застосунків одного Team ID;
///  • Keychain sharing — спільна access group у Keychain;
///  • Darwin notifications — системний сигнал між процесами, без даних.
public class IpcBridgePlugin: NSObject, FlutterPlugin, FlutterStreamHandler {

  private let appGroup = AppGroupStore()
  private let keychain = KeychainStore()

  private var sink: FlutterEventSink?
  /// Події, що прийшли до того, як Dart почав слухати EventChannel.
  private var buffer: [[String: Any]] = []
  private var observedDarwinNames = Set<String>()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = IpcBridgePlugin()
    let methods = FlutterMethodChannel(name: "ipc_bridge/methods", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: methods)
    let events = FlutterEventChannel(name: "ipc_bridge/events", binaryMessenger: registrar.messenger())
    events.setStreamHandler(instance)
  }

  // MARK: - EventChannel (native → Dart)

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

  private func emit(_ type: String, _ data: [String: Any] = [:]) {
    var payload = data
    payload["type"] = type
    DispatchQueue.main.async {
      if let sink = self.sink { sink(payload) } else { self.buffer.append(payload) }
    }
  }

  // MARK: - MethodChannel (Dart → native)

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let arg: (String) -> String = { args[$0] as? String ?? "" }

    switch call.method {
    case "pid":
      result(Int(ProcessInfo.processInfo.processIdentifier))

    // ── Відкрити інший застосунок ──
    case "canOpenUrl":
      // true лише для схем, перелічених у LSApplicationQueriesSchemes (Info.plist).
      guard let url = URL(string: arg("url")) else { return result(false) }
      result(UIApplication.shared.canOpenURL(url))

    case "openUrl":
      guard let url = URL(string: arg("url")) else { return result(false) }
      UIApplication.shared.open(url, options: [:]) { ok in result(ok) }

    case "launchApp":
      result(FlutterError(
        code: "UNSUPPORTED",
        message: "На iOS немає публічного API, щоб запустити застосунок за bundle id. Лише URL scheme або Universal Link.",
        details: nil))

    // ── App Groups ──
    case "appGroupWrite":
      respond(result) { try appGroup.write(key: arg("key"), value: arg("value")) }

    case "appGroupRead":
      respond(result) { try appGroup.read(key: arg("key")) }

    // ── Darwin notifications ──
    case "postDarwinNotification":
      CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(arg("name") as CFString), nil, nil, true)
      result(nil)

    case "observeDarwinNotification":
      observeDarwin(arg("name"))
      result(nil)

    // ── Keychain sharing ──
    case "keychainWrite":
      respond(result) { try keychain.write(key: arg("key"), value: arg("value")) }

    case "keychainRead":
      respond(result) { try keychain.read(key: arg("key")) }

    case "keychainAccessGroup":
      result(keychain.accessGroup ?? "(не задано, використовується група за замовчуванням)")

    default:
      // Android-only методи (Broadcast, Messenger, AIDL, сесія Auth) на iOS не існують.
      result(FlutterMethodNotImplemented)
    }
  }

  /// Значення → result(value), IpcError → result(FlutterError).
  private func respond(_ result: FlutterResult, _ body: () throws -> Any?) {
    do {
      result(try body())
    } catch let e as IpcError {
      result(e.flutter)
    } catch {
      result(FlutterError(code: "ERROR", message: error.localizedDescription, details: nil))
    }
  }

  // MARK: - Darwin notifications

  /// Підписка на системне сповіщення. Воно доходить, поки застосунок активний;
  /// якщо застосунок був у фоні, Shop додатково перечитує сховище при поверненні.
  private func observeDarwin(_ name: String) {
    guard !name.isEmpty, observedDarwinNames.insert(name).inserted else { return }
    // C-callback не може захоплювати контекст, тому передаємо self як «сирий» вказівник.
    let observer = Unmanaged.passUnretained(self).toOpaque()
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(),
      observer,
      { _, observer, name, _, _ in
        guard let observer, let name else { return }
        let plugin = Unmanaged<IpcBridgePlugin>.fromOpaque(observer).takeUnretainedValue()
        plugin.emit("darwin_notification", ["name": name.rawValue as String])
      },
      name as CFString,
      nil,
      .deliverImmediately)
  }
}
