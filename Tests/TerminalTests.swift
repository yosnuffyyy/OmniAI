import Foundation
import Testing

@testable import OmniCore

@Test func terminalScope() throws {
  let files = ["Docs/A file.md": "sample", "a.swift": "hello"]
  let selection = try TerminalPlan("cat 'Docs/A file.md' | grep 'am' | wc -l", files: files)
  #expect(selection.input == "sample")
  #expect(selection.stages == ["c", "gam", "l"])
  for invalid in [
    "cat ../a.swift", "cat /a.swift", "cat .env", "cat $HOME", "cat a.swift; echo no",
    "cat a.swift > x", "cat a.swift | cat a.swift", "pwd || wc", "git status", "curl test",
    "ls | sh", "ls | wc | wc | wc | wc", "head -n 99999 a.swift", "cat 'a.swift", "pwd\nls",
  ] {
    #expect(throws: TerminalIssue.self) { try TerminalPlan(invalid, files: files) }
  }
}
@Test func terminalCommands() throws {
  let files = ["t.txt": "one\ntwo\n", "Sources/x.swift": "file"]
  let head = try TerminalPlan("head -n 1 t.txt", files: files)
  #expect(head.stages == ["h1"])
  let list = try TerminalPlan("ls", files: files)
  #expect(list.input == "Sources/\nt.txt\n")
  let find = try TerminalPlan("find . | tail -n 2", files: files)
  #expect(find.input == "./Sources/x.swift\n./t.txt\n")
  #expect(find.stages == ["t2"])
  #expect(throws: TerminalIssue.self) { try TerminalPlan("grep abc missing", files: files) }
  #expect(throws: TerminalIssue.self) { try TerminalPlan("ls | head |", files: files) }
}
