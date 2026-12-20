import CryptoKit
import Foundation
import LocalAuthentication
import Security

actor VaultStore: MediaStorage {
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
      let secret: SymmetricKey
      var createdDirectory: URL?
      do {
        secret = try load(context)
        let url = try directory()
        try FileManager.default.createDirectory(
          at: url, withIntermediateDirectories: false,
          attributes: [.protectionKey: FileProtectionType.complete])
        createdDirectory = url
        try VaultFile.protectDirectory(url)
        let file = try database()
        try file.write(shelf, key: secret)
      } catch {
        // Only roll back this attempt, before atomic write completion.
        if let createdDirectory { try FileManager.default.removeItem(at: createdDirectory) }
        guard SecItemDelete(identity as CFDictionary) == errSecSuccess else {
          throw Failure.storage
        }
        throw error
      }
      // Preserve committed ciphertext and its key even when verification fails.
      let verified = try database().read(key: secret)
      key = secret
      return verified
    case .unlock:
      let secret = try load(context)
      try VaultFile.protectDirectory(directory())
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

  func readMedia(_ id: UUID) throws -> Data {
    guard let key else { throw Failure.storage }
    return try VaultAttachments(directory: directory()).load(id, key: key)
  }

  func commit(_ data: Data, id: UUID, shelf: DraftShelf) throws {
    guard let key else { throw Failure.storage }
    let attachments = VaultAttachments(directory: try directory())
    try attachments.save(data, id: id, key: key)
    do { try database().write(shelf, key: key) } catch {
      try? attachments.remove(id)
      throw error
    }
  }

  func save(_ shelf: DraftShelf) throws {
    guard let key else { throw Failure.storage }
    let old = try database().read(key: key)
    let attachments = VaultAttachments(directory: try directory())
    try database().write(shelf, key: key)
    for item in old.entries
    where item.media?.state == .saved && !shelf.entries.contains(where: { $0.id == item.id }) {
      try? attachments.remove(item.id)
    }
  }
}
