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

struct SavedChat: Codable, Sendable {
  struct Exchange: Codable, Sendable {
    let question: String
    let answer: String
    let state: ReplyBuffer.State
  }
  let provider: Provider?
  let model: String
  let exchanges: [Exchange]
  var local: LocalModel? = nil

  var valid: Bool {
    let validRoute =
      local.map { provider == nil && model == $0.rawValue }
      ?? (provider != nil && ModelCatalog.valid(model))
    return validRoute && (1...20).contains(exchanges.count)
      && exchanges.allSatisfy {
        !$0.question.isEmpty && ($0.state != .completed || !$0.answer.isEmpty)
      }
      && transcript.utf8.count <= DraftShelf.byteLimit
  }

  var transcript: String {
    (["\(provider?.rawValue ?? "On device") · \(model)"]
      + exchanges.map {
        let status = $0.state == .completed ? "Assistant" : "Assistant (incomplete)"
        return "You\n\($0.question)\n\n\(status)\n\($0.answer)"
      }).joined(separator: "\n\n")
  }
}

public struct Draft: Identifiable, Codable, Sendable {
  public let id: UUID
  public let kind: DraftKind
  public let text: String
  public fileprivate(set) var favorite = false
  fileprivate(set) var conversation: SavedChat? = nil
  fileprivate(set) var media: MediaJob? = nil
  var displayText: String { conversation?.transcript ?? text }
}

struct SavedProject: Codable, Identifiable, Sendable {
  let name: String
  let project: CodeProject
  var id: UUID { project.id }
}

public struct DraftShelf: Sendable {
  var linuxDisk: LinuxDisk?
  var secondLinuxDisk: LinuxDisk?
  private(set) var projects: [SavedProject] = []
  mutating func storeProject(_ project: CodeProject, name: String) throws {
    var list = projects.filter { $0.id != project.id }
    list.insert(SavedProject(name: name, project: project), at: 0)
    try Self.checkProjects(list)
    projects = list
  }
  mutating func removeProject(_ id: UUID) { projects.removeAll { $0.id == id } }
  private static func checkProjects(_ list: [SavedProject]) throws {
    guard list.count <= 8, Set(list.map(\.id)).count == list.count,
      try JSONEncoder().encode(list).count <= 6 * 1024 * 1024
    else { throw ProjectIssue.archive }
    for item in list {
      guard !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        item.name.utf8.count <= 120
      else { throw ProjectIssue.scope }
      try item.project.validateArchive()
    }
  }
  public static let byteLimit = 32_768
  public static let capacity = 32
  public private(set) var entries: [Draft] = []
  public init() {}

  private struct Snapshot: Codable {
    let version: Int
    let entries: [Draft]
    let projects: [SavedProject]?
    let linuxDisk: LinuxDisk?
    let secondLinuxDisk: LinuxDisk?
  }

  enum StorageError: Error { case invalid }

  func snapshot() throws -> Data {
    try JSONEncoder().encode(
      Snapshot(
        version: 1, entries: entries, projects: projects, linuxDisk: linuxDisk,
        secondLinuxDisk: secondLinuxDisk))
  }

  init(snapshot: Data) throws {
    let record = try JSONDecoder().decode(Snapshot.self, from: snapshot)
    guard record.version == 1, record.entries.count <= Self.capacity,
      Set(record.entries.map(\.id)).count == record.entries.count,
      record.entries.allSatisfy({
        $0.text.utf8.count <= Self.byteLimit
          && ($0.media == nil
            || ($0.media?.valid == true && $0.media?.studio.rawValue == $0.kind.rawValue))
          && ($0.conversation == nil || ($0.kind == .chat && $0.conversation?.valid == true))
          && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      })
    else { throw StorageError.invalid }
    guard record.linuxDisk?.valid != false, record.secondLinuxDisk?.valid != false else {
      throw StorageError.invalid
    }
    linuxDisk = record.linuxDisk
    secondLinuxDisk = record.secondLinuxDisk
    projects = record.projects ?? []
    try Self.checkProjects(projects)
    entries = record.entries
  }

  public mutating func add(_ text: String, kind: DraftKind) -> Bool {
    guard entries.count < Self.capacity, text.utf8.count <= Self.byteLimit,
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return false }
    entries.insert(Draft(id: UUID(), kind: kind, text: text), at: 0)
    return true
  }

  mutating func record(_ job: MediaJob, prompt: String, id: UUID? = nil) -> UUID? {
    guard job.valid, let kind = DraftKind(rawValue: job.studio.rawValue) else { return nil }
    if let id {
      guard let index = entries.firstIndex(where: { $0.id == id }), let old = entries[index].media,
        old.studio == job.studio, old.option == job.option, old.state != .saved,
        old.remote == nil || job.remote == old.remote
      else { return nil }
      entries[index].media = job
      return id
    }
    guard add(prompt, kind: kind) else { return nil }
    entries[0].media = job
    return entries[0].id
  }

  mutating func saveChat(_ chat: SavedChat, replacing id: UUID?) -> UUID? {
    guard chat.valid, let first = chat.exchanges.first else { return nil }
    let title = String(first.question.prefix(64))
    guard title.utf8.count <= DraftShelf.byteLimit,
      !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return nil }
    if let id {
      guard let index = entries.firstIndex(where: { $0.id == id }),
        let previous = entries[index].conversation,
        previous.provider == chat.provider, previous.local == chat.local,
        previous.model == chat.model
      else { return nil }
      entries[index] = Draft(
        id: id, kind: .chat, text: title, favorite: entries[index].favorite, conversation: chat)
      return id
    }
    guard entries.count < Self.capacity else { return nil }
    let entry = Draft(id: UUID(), kind: .chat, text: title, conversation: chat)
    entries.insert(entry, at: 0)
    return entry.id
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
        && (query.isEmpty || draft.displayText.localizedCaseInsensitiveContains(query))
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
