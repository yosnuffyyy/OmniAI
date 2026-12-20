import Foundation
import Testing

@testable import OmniCore

@Test func librarySnapshotKeepsIdentityAndRejectsUnsupportedSchemas() throws {
  var shelf = DraftShelf()
  let added = shelf.add("Résumé\n漢字", kind: .chat)
  #expect(added)
  let id = try #require(shelf.entries.first?.id)
  shelf.toggleFavorite(id: id)
  let restored = try DraftShelf(snapshot: shelf.snapshot())
  #expect(restored.entries.first?.id == id)
  #expect(restored.entries.first?.favorite == true)
  #expect(restored.entries.first?.text == "Résumé\n漢字")
  for invalid in [#"{"version":2,"entries":[]}"#, #"{"version":0,"entries":[]}"#, "{}"] {
    #expect(throws: (any Error).self) { try DraftShelf(snapshot: Data(invalid.utf8)) }
  }
}

#if canImport(CryptoKit)
  import CryptoKit

  @Test func migrateEncryptedLibrary() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let root = SymmetricKey(size: .bits256)
    var shelf = DraftShelf()
    _ = shelf.add("synthetic legacy draft", kind: .chat)
    let id = try #require(shelf.entries.first?.id)
    shelf.toggleFavorite(id: id)
    let legacy = try AES.GCM.seal(
      shelf.snapshot(), using: root, authenticating: Data("OmniAI.Library.v1".utf8))
    let original = try #require(legacy.combined)
    let future = try AES.GCM.seal(
      Data(#"{"version":99,"entries":[]}"#.utf8), using: root,
      authenticating: Data("OmniAI.Library.v1".utf8))
    let unknown = try #require(future.combined)
    try unknown.write(to: file)
    #expect(throws: (any Error).self) { try VaultFile(file: file).read(key: root) }
    #expect(try Data(contentsOf: file) == unknown)
    try original.write(to: file)
    let store = VaultFile(file: file)
    #expect(throws: (any Error).self) { try store.read(key: SymmetricKey(size: .bits256)) }
    #expect(try Data(contentsOf: file) == original)
    let migrated = try store.read(key: root)
    #expect(migrated.entries.first?.id == id)
    #expect(migrated.entries.first?.favorite == true)
    let upgraded = try Data(contentsOf: file)
    #expect(upgraded != original)
    #expect(try store.read(key: root).entries.first?.text == "synthetic legacy draft")
    #expect(try Data(contentsOf: file) == upgraded)
  }

  @Test func scopedAttachmentStorage() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = VaultAttachments(directory: folder)
    let key = SymmetricKey(size: .bits256)
    let id = UUID()
    let other = UUID()
    let bytes = Data("synthetic attachment".utf8)
    try file.save(bytes, id: id, key: key)
    try FileManager.default.copyItem(
      at: folder.appendingPathComponent(id.uuidString + ".sealed"),
      to: folder.appendingPathComponent(other.uuidString + ".sealed"))
    #expect(throws: (any Error).self) { try file.load(other, key: key) }
    #expect(throws: (any Error).self) {
      try file.save(Data(count: VaultAttachments.byteLimit + 1), id: id, key: key)
    }
    #expect(try file.load(id, key: key) == bytes)
    try file.remove(id)
    #expect(throws: (any Error).self) { try file.load(id, key: key) }
  }

  @Test func encryptedLibraryLifecycle() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = VaultFile(file: folder.appendingPathComponent("sample"))
    let key = SymmetricKey(size: .bits256)
    var shelf = DraftShelf()
    let marker = "fixture-for-local-roundtrip"
    var project = try CodeProject(files: ["demo.swift": "// protected fixture content"])
    try project.commit("fixture revision")
    try shelf.storeProject(project, name: "sample")
    let saved = shelf.add(marker, kind: .music)
    #expect(saved)
    try store.write(shelf, key: key)
    let original = try Data(contentsOf: store.file)
    #expect(original.range(of: Data(marker.utf8)) == nil)
    #expect(original.range(of: Data("protected fixture content".utf8)) == nil)
    #expect(try store.read(key: key).projects.first?.project.commits.first?.files == project.files)
    #expect(try store.read(key: key).entries.first?.text == marker)
    try store.write(shelf, key: key)
    let updated = try Data(contentsOf: store.file)
    #expect(original != updated)
    #expect(throws: (any Error).self) { try store.read(key: SymmetricKey(size: .bits256)) }
    var damaged = updated
    damaged[damaged.count / 2] ^= 1
    for bytes in [damaged, Data(updated.dropLast()), Data()] {
      try bytes.write(to: store.file)
      #expect(throws: (any Error).self) { try store.read(key: key) }
      #expect(try Data(contentsOf: store.file) == bytes)
    }
    try store.write(DraftShelf(), key: key)
    #expect(try store.read(key: key).entries.isEmpty)
  }
#endif
private actor DeferredUnlock: VaultStorage {
  private var completion: CheckedContinuation<DraftShelf, Never>?
  func configured() -> Bool { true }
  func save(_ shelf: DraftShelf) {}
  func perform(_ operation: VaultOperation) async throws -> DraftShelf {
    await withCheckedContinuation { completion = $0 }
  }
  func lock() {
    var late = DraftShelf()
    _ = late.add("late result", kind: .chat)
    completion?.resume(returning: late)
    completion = nil
  }
  func waitForPrompt() async {
    while completion == nil { await Task.yield() }
  }
}

@Test @MainActor func lockingRejectsLateAuthentication() async throws {
  let store = DeferredUnlock()
  let vault = LibraryVault(store: store)
  try await vault.restore()
  #expect(vault.locked)
  let task = vault.authenticate(.unlock)
  await store.waitForPrompt()
  let duplicate = vault.authenticate(.unlock)
  #expect(duplicate == nil)
  vault.lock()
  await task?.value
  #expect(vault.locked)
  #expect(vault.shelf.entries.isEmpty)
  #expect(!vault.busy)
}

private actor InterruptedErase: VaultStorage {
  var configuredFlag = true
  func configured() -> Bool { configuredFlag }
  func lock() {}
  func save(_ shelf: DraftShelf) throws { throw VaultFailure.storage }
  func perform(_ operation: VaultOperation) async throws -> DraftShelf {
    if case .erase = operation {
      configuredFlag = false
      throw VaultFailure.storage
    }
    var shelf = DraftShelf()
    _ = shelf.add("synthetic", kind: .chat)
    return shelf
  }
}

@Test @MainActor func uncertainEraseClearsVisibleLibrary() async throws {
  let vault = LibraryVault(store: InterruptedErase())
  try await vault.restore()
  await vault.authenticate(.unlock)?.value
  #expect(vault.shelf.entries.count == 1)
  await vault.authenticate(.erase)?.value
  #expect(vault.locked)
  #expect(vault.shelf.entries.isEmpty)
  #expect(vault.message != nil)
}

@Test @MainActor func failedSavePreservesCommittedDraft() async throws {
  let vault = LibraryVault(store: InterruptedErase())
  try await vault.restore()
  await vault.authenticate(.unlock)?.value
  let original = vault.shelf.entries.first?.id
  var acknowledged = false
  let save = vault.change({ $0 = DraftShelf() }, completed: { acknowledged = true })
  await save?.value
  #expect(!acknowledged)
  #expect(vault.message != nil)
  #expect(vault.shelf.entries.first?.id == original)
  #expect(!vault.busy)
}
