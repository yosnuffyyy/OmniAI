import Foundation

public enum DraftKind: String, CaseIterable, Codable, Sendable {
  case chat = "Chat"
  case image = "Image"
  case video = "Video"
  case speech = "Speech"
  case effects = "Sound Effects"
  case music = "Music"
  case json = "JSON"
}

public struct Draft: Identifiable, Codable, Sendable {
  public let id: UUID
  public let kind: DraftKind
  public let text: String
  public fileprivate(set) var favorite = false
}

public struct DraftShelf: Sendable {
  public static let byteLimit = 32_768
  public static let capacity = 32
  public private(set) var entries: [Draft] = []
  public init() {}

  private struct Snapshot: Codable {
    let version: Int
    let entries: [Draft]
  }

  enum StorageError: Error { case invalid }

  func snapshot() throws -> Data {
    try JSONEncoder().encode(Snapshot(version: 1, entries: entries))
  }

  init(snapshot: Data) throws {
    let record = try JSONDecoder().decode(Snapshot.self, from: snapshot)
    guard record.version == 1, record.entries.count <= Self.capacity,
      Set(record.entries.map(\.id)).count == record.entries.count,
      record.entries.allSatisfy({
        $0.text.utf8.count <= Self.byteLimit
          && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      })
    else { throw StorageError.invalid }
    entries = record.entries
  }

  public mutating func add(_ text: String, kind: DraftKind) -> Bool {
    guard entries.count < Self.capacity, text.utf8.count <= Self.byteLimit,
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return false }
    entries.insert(Draft(id: UUID(), kind: kind, text: text), at: 0)
    return true
  }

  public mutating func toggleFavorite(id: UUID) {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
    entries[index].favorite.toggle()
  }

  public func matches(search: String, kind: DraftKind?, favoritesOnly: Bool, oldestFirst: Bool)
    -> [Draft]
  {
    let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
    let results = entries.filter { draft in
      (kind == nil || kind == draft.kind) && (!favoritesOnly || draft.favorite)
        && (query.isEmpty || draft.text.localizedCaseInsensitiveContains(query))
    }
    return oldestFirst ? Array(results.reversed()) : results
  }

  public mutating func remove(id: UUID) { entries.removeAll { $0.id == id } }
}

public enum JSONTool {
  public enum Failure: Error { case oversized }
  public static func format(_ source: String) throws -> String {
    guard source.utf8.count <= DraftShelf.byteLimit else { throw Failure.oversized }
    let value = try JSONSerialization.jsonObject(
      with: Data(source.utf8), options: [.fragmentsAllowed])
    let bytes = try JSONSerialization.data(
      withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .fragmentsAllowed])
    guard bytes.count <= DraftShelf.byteLimit else { throw Failure.oversized }
    return String(decoding: bytes, as: UTF8.self)
  }
}
