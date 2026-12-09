import Flutter
import Foundation
import Security

struct IpcError: Error {
  let code: String
  let message: String

  var flutter: FlutterError { FlutterError(code: code, message: message, details: nil) }
}

// MARK: - App Group

/// Спільний UserDefaults застосунків з одним Team ID.
/// Потрібно: entitlement `com.apple.security.application-groups` = IpcAppGroupId з Info.plist.
struct AppGroupStore {
  let groupId = Bundle.main.object(forInfoDictionaryKey: "IpcAppGroupId") as? String ?? "group.com.ipcdemo.shared"

  func write(key: String, value: String) throws {
    try defaults().set(value, forKey: key)
  }

  func read(key: String) throws -> String? {
    try defaults().string(forKey: key)
  }

  private func defaults() throws -> UserDefaults {
    guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupId) != nil,
          let defaults = UserDefaults(suiteName: groupId)
    else { throw IpcError(code: "NO_APP_GROUP", message: "Немає entitlement App Groups для \(groupId)") }
    return defaults
  }
}

// MARK: - Keychain

/// Спільна keychain access group.
/// Потрібно: entitlement `keychain-access-groups` = IpcKeychainGroup з Info.plist
/// (`$(AppIdentifierPrefix)com.ipcdemo.shared` → `TEAMID.com.ipcdemo.shared`).
struct KeychainStore {
  private let service = "com.ipcdemo.shared"
  private let accessGroup = Bundle.main.object(forInfoDictionaryKey: "IpcKeychainGroup") as? String

  func write(key: String, value: String) throws {
    let query = baseQuery(key)
    SecItemDelete(query as CFDictionary)
    var add = query
    add[kSecValueData as String] = Data(value.utf8)
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    let status = SecItemAdd(add as CFDictionary, nil)
    guard status == errSecSuccess else { throw error(status) }
  }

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
    if let accessGroup, !accessGroup.isEmpty { query[kSecAttrAccessGroup as String] = accessGroup }
    return query
  }

  private func error(_ status: OSStatus) -> IpcError {
    IpcError(code: "KEYCHAIN_\(status)", message: (SecCopyErrorMessageString(status, nil) as String?) ?? "OSStatus \(status)")
  }
}
