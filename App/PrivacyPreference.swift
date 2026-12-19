import Foundation
import Security

/// Only the user's Offline Only preference. No conversations or provider keys.
actor PrivacyPreference {
  enum Failure: Error {
    case keychain(OSStatus)
    case invalidData
  }

  private var identity: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "OmniAI.Privacy.v1",
      kSecAttrAccount as String: "offlineOnly",
      kSecAttrSynchronizable as String: false,
    ]
  }

  func read() throws -> Bool? {
    var query = identity
    query[kSecReturnData as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess else { throw Failure.keychain(status) }
    guard let bytes = result as? Data, bytes.count == 1, let flag = bytes.first, flag <= 1 else {
      throw Failure.invalidData
    }
    return flag == 1
  }

  func save(_ offline: Bool) throws {
    let fields: [String: Any] = [
      kSecValueData as String: Data([offline ? 1 : 0]),
      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
    ]
    let item = identity.merging(fields) { _, new in new }
    var status = SecItemAdd(item as CFDictionary, nil)
    if status == errSecDuplicateItem {
      status = SecItemUpdate(identity as CFDictionary, fields as CFDictionary)
    }
    guard status == errSecSuccess else { throw Failure.keychain(status) }
    guard try read() == offline else { throw Failure.invalidData }
  }
}
