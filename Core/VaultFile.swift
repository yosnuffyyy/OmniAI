#if canImport(CryptoKit)
  import Foundation
  import CryptoKit

  /// Single bounded database. Only authenticated ciphertext reaches the filesystem.
  struct VaultFile: Sendable {
    let file: URL
    private static let legacy = Data("OmniAI.Library.v1".utf8)
    private static let maximum = 7 * 1024 * 1024

    func read(key: SymmetricKey) throws -> DraftShelf {
      let bytes = try ProtectedRecord.read(file, maximum: Self.maximum)
      if bytes.starts(with: ProtectedRecord.version) {
        let data = try ProtectedRecord.open(bytes, key: key, purpose: .library)
        return try DraftShelf(snapshot: data)
      }
      // The original format had no header. Authenticate and validate before atomic migration.
      let box = try AES.GCM.SealedBox(combined: bytes)
      let data = try AES.GCM.open(box, using: key, authenticating: Self.legacy)
      let shelf = try DraftShelf(snapshot: data)
      try write(shelf, key: key)
      return shelf
    }

    func write(_ shelf: DraftShelf, key: SymmetricKey) throws {
      try ProtectedRecord.write(
        shelf.snapshot(), to: file, key: key, purpose: .library, maximum: Self.maximum)
    }

    #if os(iOS)
      static func protectDirectory(_ directory: URL) throws {
        var url = directory
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try url.setResourceValues(flags)
        url.removeAllCachedResourceValues()
        guard
          try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
        else { throw DraftShelf.StorageError.invalid }
      }
    #endif
  }

  /// A random salt derives a fresh file key on each rewrite. The Keychain root stays device-bound.
  enum ProtectedRecord {
    enum Purpose {
      case library
      case attachment(UUID)

      var context: Data {
        switch self {
        case .library: Data("OmniAI.Library.v2".utf8)
        case .attachment(let id): Data(("OmniAI.Attachment.v2." + id.uuidString).utf8)
        }
      }
    }

    static let version = Data("OmniAI.sealed.v2".utf8)
    private static let saltBytes = 32

    private static func derive(_ key: SymmetricKey, salt: Data, purpose: Purpose) -> SymmetricKey {
      HKDF<SHA256>.deriveKey(
        inputKeyMaterial: key, salt: salt, info: purpose.context, outputByteCount: 32)
    }

    static func read(_ file: URL, maximum: Int) throws -> Data {
      let input = try FileHandle(forReadingFrom: file)
      defer { try? input.close() }
      guard let bytes = try input.read(upToCount: maximum + 1), bytes.count <= maximum,
        try input.read(upToCount: 1)?.isEmpty != false
      else { throw DraftShelf.StorageError.invalid }
      return bytes
    }

    static func open(_ bytes: Data, key: SymmetricKey, purpose: Purpose) throws -> Data {
      let headerSize = version.count + saltBytes
      guard bytes.starts(with: version), bytes.count > headerSize else {
        throw DraftShelf.StorageError.invalid
      }
      let header = bytes.prefix(headerSize)
      let derived = derive(key, salt: Data(header.suffix(saltBytes)), purpose: purpose)
      let box = try AES.GCM.SealedBox(combined: Data(bytes.dropFirst(headerSize)))
      return try AES.GCM.open(box, using: derived, authenticating: header)
    }

    static func write(_ data: Data, to file: URL, key: SymmetricKey, purpose: Purpose, maximum: Int)
      throws
    {
      guard data.count <= maximum else { throw DraftShelf.StorageError.invalid }
      let salt = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
      let header = version + salt
      let derived = derive(key, salt: salt, purpose: purpose)
      let box = try AES.GCM.seal(data, using: derived, authenticating: header)
      guard let combined = box.combined, header.count + combined.count <= maximum
      else { throw DraftShelf.StorageError.invalid }
      let bytes = header + combined
      guard try open(bytes, key: key, purpose: purpose) == data else {
        throw DraftShelf.StorageError.invalid
      }
      #if os(iOS)
        try bytes.write(to: file, options: [.atomic, .completeFileProtection])
      #else
        try bytes.write(to: file, options: .atomic)
      #endif
    }
  }
  /// Attachments are addressed only by native IDs inside the vault directory.
  struct VaultAttachments: Sendable {
    let directory: URL
    static let byteLimit = 8 * 1024 * 1024
    private var maximum: Int { Self.byteLimit + 128 }
    private func path(_ id: UUID) -> URL {
      directory.appendingPathComponent(id.uuidString + ".sealed")
    }
    func save(_ data: Data, id: UUID, key: SymmetricKey) throws {
      guard data.count <= Self.byteLimit else { throw DraftShelf.StorageError.invalid }
      try ProtectedRecord.write(
        data, to: path(id), key: key, purpose: .attachment(id), maximum: maximum)
    }
    func load(_ id: UUID, key: SymmetricKey) throws -> Data {
      let data = try ProtectedRecord.open(
        ProtectedRecord.read(path(id), maximum: maximum), key: key, purpose: .attachment(id))
      guard data.count <= Self.byteLimit else { throw DraftShelf.StorageError.invalid }
      return data
    }
    func remove(_ id: UUID) throws { try FileManager.default.removeItem(at: path(id)) }
  }
#endif
