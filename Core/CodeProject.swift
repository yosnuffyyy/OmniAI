import Foundation

enum ProjectIssue: String, Error {
  case scope =
    "Choose a small local folder with supported UTF-8 files. Links, hidden paths and ambiguous names are blocked."
  case limit = "Limit reached. Use up to 32 files, 32 KB and 1,000 lines per file, 256 KB total."
  case conflict = "This revision has changed. Reload the project and review the edit again."
  case invalidJSON = "Invalid JSON. Fix the syntax before applying."
  case unchanged = "No changes to review."
  case denied = "Project access ended. Open the folder again."
  case unavailable =
    "The on-device model couldn’t produce an edit. Try a shorter task or edit manually."
}

enum NativeTool: String, CaseIterable, Identifiable, Sendable {
  case edit = "Edit"
  case format = "Format JSON"
  case rename = "Rename"
  case create = "Create"
  var id: String { rawValue }
}

struct ProjectPatch: Identifiable, Sendable {
  struct Line: Sendable {
    let prefix: String
    let text: String
  }
  let id = UUID()
  fileprivate let revision: UUID
  let tool: NativeTool
  let path: String
  let destination: String
  let before: String?
  let after: String
  let valid: Bool
  let lines: [Line]

  // One full-context hunk. Use UTF-8 equality so normalization and final newline edits stay visible.
  fileprivate static func diff(_ before: String?, _ after: String) -> [Line] {
    func rows(_ value: String) -> [String] {
      value.utf8.split(separator: 10, omittingEmptySubsequences: false).map {
        String(decoding: $0, as: UTF8.self)
      }
    }
    let old = before.map(rows) ?? []
    let new = rows(after)
    var start = 0
    var end = 0
    let n = min(old.count, new.count)
    while start < n && old[start].utf8.elementsEqual(new[start].utf8) { start += 1 }
    while end < n - start
      && old[old.count - 1 - end].utf8.elementsEqual(new[new.count - 1 - end].utf8)
    { end += 1 }
    var lines = [
      Line(prefix: "@", text: "@@ -\(old.isEmpty ? 0:1),\(old.count) +1,\(new.count) @@")
    ]
    for (prefix, part) in [
      (" ", old.prefix(start)), ("-", old[start..<(old.count - end)]),
      ("+", new[start..<(new.count - end)]), (" ", old.suffix(end)),
    ] {
      for line in part {
        lines.append(
          Line(
            prefix: prefix,
            text: line.replacingOccurrences(of: "\r", with: "␍").replacingOccurrences(
              of: "\t", with: "⇥   ")))
      }
    }
    return lines
  }
}

struct CodeProject: Sendable {
  static let types: Set<String> = [
    "swift", "md", "txt", "json", "js", "ts", "py", "html", "css", "yaml", "yml", "c", "h", "cpp",
    "rs", "go",
  ]
  private let source: [String: String]
  private(set) var files: [String: String]
  private(set) var revision = UUID()
  private var checkpoint: [String: String]?
  var canUndo: Bool { checkpoint != nil }
  var dirty: Bool { !Self.identical(files, source) }

  init(files: [String: String]) throws {
    try Self.validate(files)
    self.files = files
    source = files
  }
  static func safeComponent(_ name: String) -> Bool {
    !name.isEmpty && !name.hasPrefix(".") && name.utf8.count <= 96
      && name == name.trimmingCharacters(in: .whitespaces) && !name.hasSuffix(".")
      && name.utf8.allSatisfy {
        (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
          || [32, 45, 46, 95].contains($0)
      }
  }
  private static func validate(_ files: [String: String]) throws {
    guard !files.isEmpty else { throw ProjectIssue.scope }
    guard files.count <= 32, files.values.reduce(0, { $0 + $1.utf8.count }) <= 262144 else {
      throw ProjectIssue.limit
    }
    let names = Set(files.keys.map { $0.lowercased() })
    guard names.count == files.count else { throw ProjectIssue.scope }
    for (path, text) in files {
      let parts = path.components(separatedBy: "/")
      guard parts.count <= 6, path.utf8.count <= 240, parts.allSatisfy(safeComponent),
        types.contains((path as NSString).pathExtension.lowercased()),
        !text.unicodeScalars.contains(where: {
          ($0.value < 32 && ![9, 10, 13].contains($0.value)) || $0.properties.isBidiControl
        })
      else { throw ProjectIssue.scope }
      for i in 1..<parts.count
      where names.contains(parts.prefix(i).joined(separator: "/").lowercased()) {
        throw ProjectIssue.scope
      }
      guard text.utf8.count <= DraftShelf.byteLimit, text.utf8.filter({ $0 == 10 }).count < 1000
      else { throw ProjectIssue.limit }
    }
  }
  private static func identical(_ lhs: [String: String], _ rhs: [String: String]) -> Bool {
    lhs.count == rhs.count
      && lhs.allSatisfy { path, text in rhs[path]?.utf8.elementsEqual(text.utf8) == true }
  }
  func checkSource(_ current: [String: String]) throws {
    guard Self.identical(source, current) else { throw ProjectIssue.conflict }
  }
  func search(_ query: String) -> [String] {
    files.keys.filter {
      query.isEmpty || $0.localizedCaseInsensitiveContains(query)
        || files[$0]?.localizedCaseInsensitiveContains(query) == true
    }.sorted()
  }

  func stage(_ tool: NativeTool, _ path: String, value: String) throws -> ProjectPatch {
    let before = files[path]
    guard (tool == .create) == (before == nil) else { throw ProjectIssue.scope }
    var destination = path
    var after = value
    switch tool {
    case .format:
      guard path.lowercased().hasSuffix(".json"), let before else { throw ProjectIssue.scope }
      do { after = try JSONTool.format(before) } catch { throw ProjectIssue.invalidJSON }
    case .rename:
      guard files[value] == nil, let before else { throw ProjectIssue.scope }
      destination = value
      after = before
    case .edit, .create: break
    }
    guard destination != path || before?.utf8.elementsEqual(after.utf8) != true else {
      throw ProjectIssue.unchanged
    }
    var next = files
    next[path] = nil
    next[destination] = after
    try Self.validate(next)
    let valid =
      !destination.lowercased().hasSuffix(".json")
      || (try? JSONSerialization.jsonObject(with: Data(after.utf8), options: .fragmentsAllowed))
        != nil
    return ProjectPatch(
      revision: revision, tool: tool, path: path, destination: destination, before: before,
      after: after, valid: valid, lines: ProjectPatch.diff(before, after))
  }
  mutating func apply(_ patch: ProjectPatch) throws {
    guard patch.revision == revision else { throw ProjectIssue.conflict }
    guard patch.valid else { throw ProjectIssue.invalidJSON }
    checkpoint = files
    files[patch.path] = nil
    files[patch.destination] = patch.after
    revision = UUID()
  }
  mutating func undo() throws {
    guard let checkpoint else { throw ProjectIssue.unchanged }
    files = checkpoint
    self.checkpoint = nil
    revision = UUID()
  }
}
