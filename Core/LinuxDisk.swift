import Foundation

enum LinuxFailure: Error {
  case disk, command, stopped, limit
}

/// Versioned sparse disk in the authenticated Library. A new base requires a new format ID.
struct LinuxDisk: Codable, Sendable, Equatable {
  static let size = 4 << 20
  private static let image = "rv64-04c4e67351934c3b81602698adf56f39961f53fe630f2920ad15bc9c12da971b"
  private static let page = 4096
  private let baseID: String
  private let indices: [Int]
  private let bytes: Data
  var changedKiB: Int { bytes.count / 1024 }

  var valid: Bool {
    baseID == Self.image && indices.count <= 256 && bytes.count == indices.count * Self.page
      && indices.allSatisfy { (0..<1024).contains($0) }
      && zip(indices, indices.dropFirst()).allSatisfy { $0 < $1 }
  }

  init(base: Data, disk: Data) throws {
    guard base.count == Self.size, disk.count == Self.size else { throw LinuxFailure.disk }
    baseID = Self.image
    var pages: [Int] = []
    var changes = Data()
    for offset in stride(from: 0, to: Self.size, by: Self.page) {
      let from = base.startIndex + offset
      let to = disk.startIndex + offset
      let part = disk[to..<(to + Self.page)]
      if part != base[from..<(from + Self.page)] {
        guard pages.count < 256 else { throw LinuxFailure.limit }
        pages.append(offset / Self.page)
        changes.append(part)
      }
    }
    indices = pages
    bytes = changes
  }

  func restore(base: Data) throws -> Data {
    guard valid, base.count == Self.size else { throw LinuxFailure.disk }
    var result = base
    for (i, index) in indices.enumerated() {
      let offset = result.startIndex + index * Self.page
      let start = bytes.startIndex + i * Self.page
      result.replaceSubrange(
        offset..<(offset + Self.page), with: bytes[start..<(start + Self.page)])
    }
    return result
  }
}

#if OMNI_C || SWIFT_PACKAGE
  struct LinuxCommand: Sendable {
    let line: String
    static let examples = [
      "uname -sm", "ls /", "write note hello", "cat note", "id", "ls /bin", "pwd", "date",
    ]
    // BusyBox colors directory names on a TTY. Discard whole control sequences.
    static func plain(_ text: String) -> String {
      enum Mode { case normal, escape, control }
      var mode = Mode.normal
      var visible: [UInt8] = []
      for byte in text.utf8 {
        switch mode {
        case .normal:
          if byte == 27 {
            mode = .escape
          } else if byte == 10 || byte == 9 || (32...126).contains(byte) {
            visible.append(byte)
          }
        case .escape: mode = byte == 91 ? .control : .normal
        case .control:
          if (64...126).contains(byte) { mode = .normal }
        }
      }
      return String(decoding: visible, as: UTF8.self).trimmingCharacters(
        in: .whitespacesAndNewlines)
    }

    init(_ text: String) throws {
      guard text.utf8.count <= 192,
        text.utf8.allSatisfy({
          (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0)
            || " .,_-/".utf8.contains($0)
        })
      else { throw LinuxFailure.command }
      let parts = text.split(separator: " ").map(String.init)
      guard let verb = parts.first else { throw LinuxFailure.command }
      let args = Array(parts.dropFirst())
      let command = parts.joined(separator: " ")
      switch verb {
      case "write", "cat", "wc":
        guard let name = args.first, name.count <= 40, !name.contains("/"), !name.contains(".")
        else { throw LinuxFailure.command }
        let path = "/omni_" + name
        if verb == "write" {
          guard args.count > 1 else { throw LinuxFailure.command }
          line = "echo '" + args.dropFirst().joined(separator: " ") + "' > " + path
        } else {
          guard args.count == 1 else { throw LinuxFailure.command }
          line = "/bin/busybox " + verb + " " + path
        }
      case "echo":
        line = "echo '" + args.joined(separator: " ") + "'"
      default:
        guard
          [
            "uname", "uname -a", "uname -sm", "uname -m", "ls", "ls /", "ls /bin", "ls -l",
            "ls -la", "date", "id", "pwd", "whoami", "uptime", "free", "ps", "df", "df -h",
            "busybox",
          ].contains(command)
        else { throw LinuxFailure.command }
        line = command == "busybox" ? "/bin/busybox" : "/bin/busybox " + command
      }
    }
  }
#endif
