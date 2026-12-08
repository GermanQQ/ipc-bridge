import Flutter
import Foundation
import Security

/// Помилка, яку можна віддати в Dart як FlutterError.
struct IpcError: Error {
  let code: String
  let message: String
  var details: String? = nil

  var flutter: FlutterError { FlutterError(code: code, message: message, details: details) }
}

// MARK: - App Groups

/// Спільний контейнер для застосунків одного Team ID.
///
/// Ідентифікатор групи береться з Info.plist (ключ `IpcAppGroupId`), а дозвіл на неї —
/// з entitlement `com.apple.security.application-groups`. Пишемо і в UserDefaults(suiteName:),
/// і у файл, щоб показати обидва способи.
struct AppGroupStore {

  let groupId: String = Bundle.main.object(forInfoDictionaryKey: "IpcAppGroupId") as? String
    ?? "group.com.ipcdemo.shared"

  private var defaults: UserDefaults? { UserDefaults(suiteName: groupId) }

  /// nil означає, що entitlement для цієї групи відсутній.
  private var fileURL: URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: groupId)?
      .appendingPathComponent("shared_message.txt")
  }

  /// Повертає шлях до файлу в контейнері групи.
  func write(key: String, value: String) throws -> String {
    guard let file = fileURL else { throw noGroup }
    defaults?.set(value, forKey: key)
    do {
      try value.write(to: file, atomically: true, encoding: .utf8)
    } catch {
      throw IpcError(code: "IO", message: error.localizedDescription)
    }
    return file.path
  }

  func read(key: String) throws -> [String: Any] {
    guard let file = fileURL else { throw noGroup }
    return [
      "userDefaults": defaults?.string(forKey: key) as Any,
      "file": (try? String(contentsOf: file, encoding: .utf8)) as Any,
    ]
  }

  private var noGroup: IpcError {
    IpcError(
      code: "NO_APP_GROUP",
      message: "Контейнер групи \(groupId) недоступний. Перевірте capability App Groups у Signing & Capabilities.")
  }
}

// MARK: - Keychain sharing

/// Спільна keychain access group.
///
/// Група з Info.plist (`IpcKeychainGroup` = `$(AppIdentifierPrefix)com.ipcdemo.shared`) після збірки
/// перетворюється на `TEAMID.com.ipcdemo.shared`. Та сама група має бути в entitlement
/// `keychain-access-groups` обох застосунків, інакше SecItem* поверне errSecMissingEntitlement.
struct KeychainStore {

  private let service = "com.ipcdemo.shared"

  let accessGroup: String? = {
    guard let g = Bundle.main.object(forInfoDictionaryKey: "IpcKeychainGroup") as? String, !g.isEmpty else {
      return nil
    }
    return g
  }()

  /// Повертає назву групи, у яку записали.
  func write(key: String, value: String) throws -> String {
    let query = baseQuery(key)
    SecItemDelete(query as CFDictionary)  // upsert: видаляємо старий запис, якщо був

    var add = query
    add[kSecValueData as String] = Data(value.utf8)
    // Доступно і у фоні після першого розблокування пристрою.
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

    let status = SecItemAdd(add as CFDictionary, nil)
    guard status == errSecSuccess else { throw error(status) }
    return accessGroup ?? "default group"
  }

  /// nil, якщо запису немає.
  func read(key: String) throws -> String? {
    var query = baseQuery(key)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne

    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    switch status {
    case errSecSuccess: return (item as? Data).flatMap { String(data: $0, encoding: .utf8) }
    case errSecItemNotFound: return nil
    default: throw error(status)
    }
  }

  private func baseQuery(_ key: String) -> [String: Any] {
    var query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: key,
    ]
    if let group = accessGroup { query[kSecAttrAccessGroup as String] = group }
    return query
  }

  private func error(_ status: OSStatus) -> IpcError {
    let text = (SecCopyErrorMessageString(status, nil) as String?) ?? "OSStatus \(status)"
    let hint = status == errSecMissingEntitlement
      ? "Немає entitlement keychain-access-groups для \(accessGroup ?? "-")"
      : nil
    return IpcError(code: "KEYCHAIN_\(status)", message: text, details: hint)
  }
}
