import Foundation
import Testing

@testable import OmniCore

@Test func linuxReportLimits() throws {
  let valid = try #require(LinuxReport(Data("[100,90,50000,4126,6300]".utf8)))
  #expect(valid.recovery == 90)
  #expect(valid.boot == 100)
  for invalid in [
    "[]", "[0,1,2,4126,4]", "[10,1,2,28,4]", "[1,2,3,4126,65537]", "[60001,2,3,4126,1]",
    "[1,1,3,4126,4,5]", "[1,1,3,4127,3]", "[1,2,3,4126,-1]",
  ] {
    #expect(LinuxReport(Data(invalid.utf8)) == nil)
  }
}

@Test func linuxDiskLifecycle() throws {
  let original = Data(repeating: 0, count: LinuxDisk.size)
  var disk = original
  disk[0] = 77
  disk[disk.count - 1] = 88
  let saved = try LinuxDisk(base: original, disk: disk)
  var shelf = DraftShelf()
  shelf.linuxDisk = saved
  shelf.secondLinuxDisk = try LinuxDisk(base: original, disk: original)
  var reopened = try DraftShelf(snapshot: shelf.snapshot())
  let restored = try #require(reopened.linuxDisk)
  reopened.linuxDisk = nil
  let retained = try DraftShelf(snapshot: reopened.snapshot())
  #expect(retained.linuxDisk == nil)
  #expect(try retained.secondLinuxDisk?.restore(base: original) == original)
  #expect(try restored.restore(base: original) == disk)
  #expect(throws: LinuxFailure.self) { try restored.restore(base: Data()) }
  #expect(throws: LinuxFailure.self) {
    try LinuxDisk(base: original, disk: Data(repeating: 1, count: LinuxDisk.size))
  }
  let legacy = try DraftShelf(snapshot: Data(#"{"version":1,"entries":[]}"#.utf8))
  #expect(legacy.linuxDisk == nil)
}

@Test func linuxConsoleFormatting() {
  let console = "\u{1b}[1;34mbin\u{1b}[0m\n\u{1b}[1;34metc\u{1b}[0m\n"
  #expect(LinuxCommand.plain(console) == "bin\netc")
  #expect(LinuxCommand.plain("hello [x]\u{1b}[2K\nok\u{1b}[3") == "hello [x]\nok")
}

@Test func linuxConsolePolicy() throws {
  #expect(try LinuxCommand("uname -sm").line == "/bin/busybox uname -sm")
  #expect(try LinuxCommand("write note hello world").line == "echo 'hello world' > /omni_note")
  for line in [
    "", "sh", "cat ../files", "write ../x y", "echo hi; ls", "write f a'b", "cat /dev/zero",
    "uname\nid", "write f $(id)", "poweroff", "write x " + String(repeating: "a", count: 256),
  ] {
    #expect(throws: LinuxFailure.self) { try LinuxCommand(line) }
  }
}
