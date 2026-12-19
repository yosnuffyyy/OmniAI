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

  @Test func encryptedLibraryLifecycle() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = VaultFile(file: folder.appendingPathComponent("sample"))
    let key = SymmetricKey(size: .bits256)
    var shelf = DraftShelf()
    let marker = "fixture-for-local-roundtrip"
    let saved = shelf.add(marker, kind: .music)
    #expect(saved)
    try store.write(shelf, key: key)
    let original = try Data(contentsOf: store.file)
    #expect(original.range(of: Data(marker.utf8)) == nil)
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
