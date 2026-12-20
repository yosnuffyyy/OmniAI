import Foundation
import Testing

@testable import OmniCore

@Test func atomicReview() throws {
  var p = try CodeProject(files: ["a.swift": "let a = 1", "b.json": "[]", "secret.md": "ignore"])
  let scope: Set<String> = ["a.swift", "b.json"]
  let edits = [FileEdit(path: "a.swift", text: "let a = 2"), FileEdit(path: "b.json", text: "[2]")]
  let batch = try p.propose(edits, selected: scope)
  #expect(throws: ProjectIssue.self) { try p.propose([edits[0], edits[0]], selected: scope) }
  #expect(throws: ProjectIssue.self) {
    try p.propose([edits[1], FileEdit(path: "secret.md", text: "changed")], selected: scope)
  }
  let invalid = try p.propose([edits[0], FileEdit(path: "b.json", text: "{")], selected: scope)
  #expect(throws: ProjectIssue.self) { try p.applyBatch(invalid) }
  #expect(p.files["a.swift"] == "let a = 1")
  try p.applyBatch(batch)
  #expect(p.files["b.json"] == "[2]")
  #expect(throws: ProjectIssue.conflict) { try p.applyBatch(batch) }
  try p.undo()
  #expect(p.files["b.json"] == "[]")
  #expect(p.files["a.swift"] == "let a = 1")
}

@Test func projectArchive() throws {
  var shelf = DraftShelf()
  var p = try CodeProject(files: ["notes.md": "old"])
  try p.commit("First")
  try p.apply(p.stage(.edit, "notes.md", value: "new"))
  try shelf.storeProject(p, name: "Example")
  let restored = try DraftShelf(snapshot: shelf.snapshot())
  var copy = try #require(restored.projects.first?.project)
  #expect(copy.files["notes.md"] == "new")
  #expect(copy.changedPaths == ["notes.md"])
  try copy.commit("Second")
  try shelf.storeProject(copy, name: "Example")
  #expect(shelf.projects.count == 1)
  #expect(copy.changedPaths.isEmpty)
  #expect(throws: ProjectIssue.unchanged) { try copy.commit("Empty") }
  try copy.undo()
  #expect(copy.files["notes.md"] == "old")
  shelf.removeProject(copy.id)
  #expect(shelf.projects.isEmpty)
}

@Test func syntaxRanges() throws {
  let text = "let url = \"https://example.com/🌙\" // sample\nlet count = 4"
  let spans = CodeSyntax.spans(text, path: "Demo.swift")
  #expect(spans.map(\.style) == [.keyword, .string, .comment, .keyword, .number])
  #expect((text as NSString).substring(with: spans[2].range) == "// sample")
  #expect(CodeSyntax.spans("plain text", path: "notes.txt").isEmpty)
}

#if os(macOS)
  @Test func gitInteroperability() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    var project = try CodeProject(files: [
      "A/b c.swift": "let city = \"大阪\"\n", "A.txt": "", "notes.md": "first",
    ])
    try project.commit("Initial import")
    try project.apply(project.stage(.edit, "notes.md", value: "replacement\n"))
    try project.commit("Update notes")
    let file = root.appendingPathComponent("history.bundle")
    try GitBundle.export(project).write(to: file)
    func git(_ args: [String]) throws -> String {
      let process = Process()
      process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
      process.currentDirectoryURL = root
      process.arguments = args
      let pipe = Pipe()
      process.standardOutput = pipe
      try process.run()
      process.waitUntilExit()
      try #require(process.terminationStatus == 0)
      return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }
    _ = try git(["clone", "history.bundle", "checkout"])
    _ = try git(["-C", "checkout", "fsck", "--strict"])
    #expect(try git(["-C", "checkout", "log", "--format=%s"]) == "Update notes\nInitial import\n")
    for (path, text) in project.files {
      let data = try Data(contentsOf: root.appendingPathComponent("checkout/" + path))
      #expect(data == Data(text.utf8))
    }
  }
#endif
