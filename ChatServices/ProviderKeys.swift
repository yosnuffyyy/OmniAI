import Foundation
import Security

actor ProviderKeys {
  private let service: String
  init(service: String = "OmniAI.Chat.v1") { self.service = service }
  private func identity(_ provider: Provider) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: provider.endpoint,
      kSecAttrSynchronizable as String: false,
    ]
  }

  func read(_ provider: Provider) throws -> String {
    try Task.checkCancellation()
    var query = identity(provider)
    query[kSecReturnData as String] = true
    var value: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &value)
    if status == errSecItemNotFound { throw ChatIssue.key }
    guard status == errSecSuccess, let data = value as? Data,
      let key = String(data: data, encoding: .utf8)
    else { throw ChatIssue.storage }
    try provider.validate(key)
    return key
  }

  func save(_ key: String, for provider: Provider) throws {
    try provider.validate(key)
    try Task.checkCancellation()
    let fields: [String: Any] = [
      kSecValueData as String: Data(key.utf8),
      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
    ]
    let item = identity(provider).merging(fields) { _, new in new }
    var status = SecItemAdd(item as CFDictionary, nil)
    if status == errSecDuplicateItem {
      status = SecItemUpdate(identity(provider) as CFDictionary, fields as CFDictionary)
    }
    guard status == errSecSuccess, try read(provider) == key else { throw ChatIssue.storage }
  }

  func remove(_ provider: Provider) throws {
    let status = SecItemDelete(identity(provider) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else { throw ChatIssue.storage }
  }
}
