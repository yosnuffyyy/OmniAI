#if canImport(CryptoKit)
  import Foundation
  import CryptoKit

  /// Single bounded database. Only authenticated ciphertext reaches the filesystem.
  struct VaultFile: Sendable {
    let file: URL
    private static let domain = Data("OmniAI.Library.v1".utf8)
    private static let maximum = 7 * 1024 * 1024

    func read(key: SymmetricKey) throws -> DraftShelf {
      let input = try FileHandle(forReadingFrom: file)
      defer { try? input.close() }
      guard let bytes = try input.read(upToCount: Self.maximum + 1), bytes.count <= Self.maximum,
        try input.read(upToCount: 1)?.isEmpty != false
      else { throw DraftShelf.StorageError.invalid }
      let box = try AES.GCM.SealedBox(combined: bytes)
      let data = try AES.GCM.open(box, using: key, authenticating: Self.domain)
      return try DraftShelf(snapshot: data)
    }

    func write(_ shelf: DraftShelf, key: SymmetricKey) throws {
      let box = try AES.GCM.seal(shelf.snapshot(), using: key, authenticating: Self.domain)
      guard let sealed = box.combined, sealed.count <= Self.maximum else {
        throw DraftShelf.StorageError.invalid
      }
      #if os(iOS)
        try sealed.write(to: file, options: [.atomic, .completeFileProtection])
      #else
        try sealed.write(to: file, options: .atomic)
      #endif
    }
  }
#endif
