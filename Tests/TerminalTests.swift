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

@Test func terminalPython() throws {
  let files = ["src/demo.py": "print('one')"]
  let script = try TerminalPlan("python demo.py | wc -w", files: files, directory: "src")
  #expect(script.script == "src/demo.py")
  #expect(script.stages == ["python", "w"])
  let inline = try TerminalPlan("python3 -c 'print(1 | 2)' | sort", files: files)
  #expect(inline.input == "print(1 | 2)")
  let error = try inline.execute { _, _ in Data([1, 65]) }
  #expect(error.1 == 1 && error.0 == "A")
  for bad in [
    "python", "python -c", "python -m pip", "ls | python", "python /src/demo.py",
    "python src/demo.py x", "python -c 'x' | python",
  ] {
    #expect(throws: TerminalIssue.self) { try TerminalPlan(bad, files: files) }
  }
}

@Test func offlinePackages() throws {
  var project = try CodeProject(files: ["t.py": "pass"])
  let before = project.revision
  let install = try TerminalPlan("pkg install omnistats@1.0.0", files: [:])
  project.setPackages(try #require(install.selection))
  #expect(before != project.revision)
  let saved = try JSONDecoder().decode(CodeProject.self, from: JSONEncoder().encode(project))
  #expect(saved.packages == [.omnistats])
  let remove = try TerminalPlan("pkg remove omnistats", files: [:], packages: saved.packages)
  #expect(remove.selection == [])
  for bad in [
    "pkg install https://invalid", "pkg install omnistats@2", "pkg install unknown",
    "pkg install omniunits | wc", "pip install x",
  ] {
    #expect(throws: TerminalIssue.self) { try TerminalPlan(bad, files: [:]) }
  }
}

@Test func terminalNavigationAndFilters() throws {
  let files = ["src/a.txt": "red:2\nBlue:1\nred:3\n"]
  let cd = try TerminalPlan("cd src", files: files)
  #expect(cd.directory == "src")
  let plan = try TerminalPlan(
    "cut -d : -f 1 a.txt | tr a-z A-Z | sort -r | uniq -c", files: files, directory: cd.directory)
  let output = try plan.execute { _, _ in throw TerminalIssue.blocked }
  #expect(output.0 == "2 RED\n1 BLUE\n")
  let parent = try TerminalPlan("cd ..", files: files, directory: cd.directory)
  #expect(parent.directory.isEmpty)
  for bad in [
    "cd ..", "cd src/../..", "cd /", "cd nowhere", "cd src | pwd", "echo test | cut -d : -f 0",
  ] {
    #expect(throws: TerminalIssue.self) { try TerminalPlan(bad, files: files) }
  }
}
