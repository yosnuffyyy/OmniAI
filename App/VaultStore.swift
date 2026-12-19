import CryptoKit
import Foundation
import LocalAuthentication
import Security

actor VaultStore: VaultStorage {
  typealias Failure = VaultFailure
  typealias Operation = VaultOperation
  private var pending: LAContext?
  private var key: SymmetricKey?

  private var identity: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "OmniAI.Library.v1",
      kSecAttrAccount as String: "database",
      kSecAttrSynchronizable as String: false,
    ]
  }

  private func directory() throws -> URL {
    try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask,
      appropriateFor: nil, create: true
    ).appendingPathComponent("LibraryVault", isDirectory: true)
  }

  private func database() throws -> VaultFile {
    VaultFile(file: try directory().appendingPathComponent("library.sealed"))
  }

  func configured() throws -> Bool {
    let url = try directory()
    let names = try FileManager.default.contentsOfDirectory(
      atPath: url.deletingLastPathComponent().path)
    if names.contains(url.lastPathComponent) { return true }
    var query = identity
    query[kSecReturnAttributes as String] = true
    let context = LAContext()
    context.interactionNotAllowed = true
    query[kSecUseAuthenticationContext as String] = context
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    switch status {
    case errSecItemNotFound: return false
    case errSecSuccess, errSecInteractionNotAllowed, errSecAuthFailed: return true
    default: throw Failure.storage
    }
  }

  func lock() {
    pending?.invalidate()
    pending = nil
    key = nil
  }

  func perform(_ operation: Operation) async throws -> DraftShelf {
    let context = LAContext()
    pending = context
    defer {
      if pending === context { pending = nil }
      context.invalidate()
    }
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
      throw Failure.unavailable
    }
    let reason: String
    switch operation {
    case .create: reason = "Protect your Library and lock OmniAI on this iPhone."
    case .unlock: reason = "Unlock your encrypted OmniAI Library."
    case .erase: reason = "Permanently erase the encrypted Library and its key."
    }
    let accepted: Bool = await withCheckedContinuation { continuation in
      context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
        continuation.resume(returning: success)
      }
    }
    guard accepted, pending === context, !Task.isCancelled else { throw Failure.authentication }

    switch operation {
    case .create(let shelf):
      guard try !configured() else { throw Failure.storage }
      guard
        let control = SecAccessControlCreateWithFlags(
          nil,
          kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil)
      else { throw Failure.storage }
      var item = identity
      item[kSecAttrAccessControl as String] = control
      item[kSecValueData as String] = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
      guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Failure.storage }
      do {
        let secret = try load(context)
        var url = try directory()
        try FileManager.default.createDirectory(
          at: url, withIntermediateDirectories: false,
          attributes: [.protectionKey: FileProtectionType.complete])
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try url.setResourceValues(flags)
        guard
          try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
        else { throw Failure.storage }
        let file = try database()
        try file.write(shelf, key: secret)
        let verified = try file.read(key: secret)
        key = secret
        return verified
      } catch {
        // No prior vault existed. Keep any committed ciphertext and key for recovery.
        if let file = try? database(), !FileManager.default.fileExists(atPath: file.file.path) {
          try? FileManager.default.removeItem(at: file.file.deletingLastPathComponent())
          SecItemDelete(identity as CFDictionary)
        }
        throw error
      }
    case .unlock:
      let secret = try load(context)
      let shelf = try database().read(key: secret)
      key = secret
      return shelf
    case .erase:
      key = nil
      let url = try directory()
      let status = SecItemDelete(identity as CFDictionary)
      guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.storage }
      do { try FileManager.default.removeItem(at: url) } catch CocoaError.fileNoSuchFile {}
      guard try !configured() else { throw Failure.storage }
      return DraftShelf()
    }
  }

  private func load(_ context: LAContext) throws -> SymmetricKey {
    var query = identity
    query[kSecReturnData as String] = true
    query[kSecUseAuthenticationContext as String] = context
    var result: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data, data.count == 32
    else { throw Failure.storage }
    return SymmetricKey(data: data)
  }

  func save(_ shelf: DraftShelf) throws {
    guard let key else { throw Failure.storage }
    try database().write(shelf, key: key)
  }
}
