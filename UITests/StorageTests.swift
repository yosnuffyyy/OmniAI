import CryptoKit
import XCTest

final class StorageTests: XCTestCase {
  func testProtectedLibraryAndAttachments() throws {
    let manager = FileManager.default
    let folder = manager.temporaryDirectory.appendingPathComponent(
      UUID().uuidString, isDirectory: true)
    try manager.createDirectory(
      at: folder, withIntermediateDirectories: false,
      attributes: [.protectionKey: FileProtectionType.complete])
    defer { try? manager.removeItem(at: folder) }
    try VaultFile.protectDirectory(folder)
    let values = try folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
    XCTAssertEqual(values.isExcludedFromBackup, true)
    let file = VaultFile(file: folder.appendingPathComponent("library.sealed"))
    let key = SymmetricKey(size: .bits256)
    var shelf = DraftShelf()
    XCTAssertTrue(shelf.add("synthetic session", kind: .chat))
    try file.write(shelf, key: key)
    let original = try Data(contentsOf: file.file)
    XCTAssertNil(original.range(of: Data("synthetic session".utf8)))
    XCTAssertThrowsError(try file.read(key: SymmetricKey(size: .bits256)))
    XCTAssertEqual(try Data(contentsOf: file.file), original)
    XCTAssertEqual(try file.read(key: key).entries.first?.text, "synthetic session")
    let attachments = VaultAttachments(directory: folder)
    let id = UUID()
    let content = Data("synthetic attachment for storage tests".utf8)
    try attachments.save(content, id: id, key: key)
    XCTAssertEqual(try attachments.load(id, key: key), content)
    XCTAssertThrowsError(try attachments.load(id, key: SymmetricKey(size: .bits256)))
    try attachments.remove(id)
    XCTAssertThrowsError(try attachments.load(id, key: key))
    try file.write(DraftShelf(), key: key)
    XCTAssertTrue(try file.read(key: key).entries.isEmpty)
  }
}
