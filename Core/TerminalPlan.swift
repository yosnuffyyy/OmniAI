#if SWIFT_PACKAGE || OMNI_B
  import Foundation

  enum TerminalIssue: String, Error {
    case blocked = "Blocked. No external commands, network or redirects."
    case syntax = "Check arguments and quotes. Only the first command takes a file."
    case file = "Choose a relative path from this project."
    case budget = "Limit reached. Use up to 512 command bytes, four stages and 32 KB of text."
    case guest = "The interpreter stopped. Try a smaller input or a shorter pattern."
  }

  struct TerminalPlan: Sendable {
    let input: String
    let stages: [String]
    private(set) var directory: String
    private(set) var selection: Set<PythonPackage>?
    private(set) var script: String?
    static let help = """
      pwd   cd [folder]   ls [folder]   find [folder]
      echo TEXT   python FILE.py   python -c 'CODE'
      pkg list   pkg install NAME   pkg remove NAME
      cat FILE   wc [-l|-w|-c] FILE
      head [-n N] FILE   tail [-n N] FILE
      grep [-F] 'literal' FILE
      sort [-r] FILE   uniq [-c] FILE
      tr a-z A-Z FILE   cut -d : -f 2 FILE

      Quote paths with spaces. Pipe output into another filter without a filename. ASCII whitespace for words, byte ordering for sort.
      """
    init(
      _ command: String, files: [String: String], directory: String = "",
      packages: Set<PythonPackage> = []
    ) throws {
      self.directory = directory
      guard command.utf8.count <= 512 else { throw TerminalIssue.budget }
      var text = ""
      var filters: [String] = []
      let pipeline = try Self.parse(command)
      for (index, parts) in pipeline.enumerated() {
        var args = Array(parts.dropFirst())
        let verb = parts[0]
        if verb == "pkg" {
          guard pipeline.count == 1 else { throw TerminalIssue.syntax }
          if args == ["list"] {
            text =
              PythonPackage.allCases.map {
                (packages.contains($0) ? "installed " : "available ") + $0.pin
              }.joined(separator: "\n") + "\n"
          } else {
            guard args.count == 2, ["install", "remove"].contains(args[0]),
              let item = PythonPackage.allCases.first(where: {
                args[1] == $0.rawValue || args[1] == $0.pin
              })
            else { throw TerminalIssue.blocked }
            var next = packages
            if args[0] == "install" { next.insert(item) } else { next.remove(item) }
            selection = next
            text = item.pin + (next.contains(item) ? " installed" : " removed")
          }
          continue
        }
        if verb == "cd" {
          guard pipeline.count == 1, args.count <= 1 else { throw TerminalIssue.syntax }
          let target = args.isEmpty ? "" : try Self.resolve(args[0], in: directory)
          guard target.isEmpty || files.keys.contains(where: { $0.hasPrefix(target + "/") }) else {
            throw TerminalIssue.file
          }
          self.directory = target
          continue
        }
        if verb == "echo" {
          guard index == 0 else { throw TerminalIssue.syntax }
          text = args.joined(separator: " ") + "\n"
          continue
        }
        if verb == "python" || verb == "python3" {
          guard index == 0 else { throw TerminalIssue.syntax }
          if args.count == 2, args[0] == "-c" {
            text = args[1]
          } else {
            guard args.count == 1, args[0].hasSuffix(".py") else { throw TerminalIssue.syntax }
            let path = try Self.resolve(args[0], in: directory)
            guard let source = files[path] else { throw TerminalIssue.file }
            script = path
            text = source
          }
          guard
            !text.unicodeScalars.contains(where: { $0.properties.isBidiControl || $0.value == 0 })
          else { throw TerminalIssue.blocked }
          filters.append("python")
          continue
        }
        if ["ls", "find", "pwd"].contains(verb) {
          guard index == 0, args.count <= 1 else { throw TerminalIssue.syntax }
          if verb == "pwd" {
            guard args.isEmpty else { throw TerminalIssue.syntax }
            text = "/project" + (directory.isEmpty ? "" : "/" + directory) + "\n"
          } else {
            let folder = try Self.resolve(args.first ?? ".", in: directory)
            let prefix = folder.isEmpty ? "" : folder + "/"
            var paths = Set<String>()
            for path in files.keys where path.hasPrefix(prefix) {
              if verb == "find" {
                paths.insert(
                  (args.first ?? ".").trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/"
                    + path.dropFirst(prefix.count))
              } else {
                let relative = path.dropFirst(prefix.count)
                paths.insert(
                  relative.firstIndex(of: "/").map { String(relative[...$0]) } ?? String(relative))
              }
            }
            guard !paths.isEmpty else { throw TerminalIssue.file }
            text = paths.sorted().joined(separator: "\n") + "\n"
          }
          continue
        }
        guard ["cat", "wc", "head", "tail", "grep", "sort", "uniq", "cut", "tr"].contains(verb)
        else {
          throw TerminalIssue.blocked
        }
        if index == 0 {
          guard let path = args.popLast(), let source = files[try Self.resolve(path, in: directory)]
          else {
            throw TerminalIssue.file
          }
          text = source
        }
        let filter: String
        switch verb {
        case "cut":
          guard args.count == 4, args[0] == "-d", args[1].utf8.count == 1, args[2] == "-f",
            let field = Int(args[3]), (1...1024).contains(field)
          else { throw TerminalIssue.syntax }
          filter = "cut" + args[1] + String(field)
        case "tr":
          guard args == ["a-z", "A-Z"] || args == ["A-Z", "a-z"] else { throw TerminalIssue.syntax }
          filter = args[0] == "a-z" ? "upper" : "lower"
        case "sort" where args == ["-r"]: filter = "reverse"
        case "uniq" where args == ["-c"]: filter = "count"
        case "cat", "uniq", "sort":
          guard args.isEmpty else { throw TerminalIssue.syntax }
          filter = verb == "cat" ? "c" : verb == "sort" ? "sort" : "u"
        case "wc":
          guard args.count <= 1,
            let code = ["": "a", "-l": "l", "-w": "w", "-c": "b"][args.first ?? ""]
          else { throw TerminalIssue.syntax }
          filter = code
        case "head", "tail":
          if args.isEmpty { args = ["-n", "10"] }
          guard args.count == 2, args[0] == "-n", let count = Int(args[1]),
            (0...1000).contains(count)
          else { throw TerminalIssue.syntax }
          filter = (verb == "head" ? "h" : "t") + String(count)
        case "grep":
          if args.first == "-F" { args.removeFirst() }
          guard args.count == 1, !args[0].isEmpty, args[0].utf8.count <= 256 else {
            throw TerminalIssue.syntax
          }
          filter = "g" + args[0]
        default: throw TerminalIssue.blocked
        }
        filters.append(filter)
      }
      guard text.utf8.count <= DraftShelf.byteLimit else { throw TerminalIssue.budget }
      input = text
      stages = filters
    }

    private static func resolve(_ path: String, in directory: String) throws -> String {
      guard !path.isEmpty, !path.hasPrefix("/") else { throw TerminalIssue.file }
      var parts = directory.split(separator: "/")
      for part in path.split(separator: "/") where part != "." {
        if part == ".." {
          guard parts.popLast() != nil else { throw TerminalIssue.file }
        } else {
          parts.append(part)
        }
      }
      return parts.joined(separator: "/")
    }

    private static func parse(_ command: String) throws -> [[String]] {
      var pipeline: [[String]] = []
      var args: [String] = []
      var quote: Character?
      var token = ""
      var started = false
      func flush() {
        if started || !token.isEmpty {
          started = false
          args.append(token)
          token = ""
        }
      }
      func finish() throws {
        flush()
        guard !args.isEmpty else { throw TerminalIssue.syntax }
        guard pipeline.count < 4 else { throw TerminalIssue.budget }
        pipeline.append(args)
        args = []
      }
      guard
        !command.unicodeScalars.contains(where: {
          $0.value < 32 || $0.properties.isBidiControl || $0.value == 127
        })
      else { throw TerminalIssue.blocked }
      for char in command {
        if let closing = quote {
          if char == closing { quote = nil } else { token.append(char) }
        } else if char == "'" || char == "\"" {
          started = true
          quote = char
        } else if char == "|" {
          try finish()
        } else if char == " " {
          flush()
        } else if ";<>$&\u{60}\\*?(){}".contains(char) {
          throw TerminalIssue.blocked
        } else {
          token.append(char)
        }
      }
      guard quote == nil else { throw TerminalIssue.syntax }
      try finish()
      return pipeline
    }

    func execute(filter: @Sendable (String, Data) throws -> Data) throws -> (String, Int) {
      let deadline = ContinuousClock.now.advanced(by: .seconds(3))
      var bytes = Data(input.utf8)
      var status = 0
      for stage in stages {
        try Task.checkCancellation()
        guard ContinuousClock.now < deadline else { throw TerminalIssue.budget }
        if stage == "python" {
          let reply = try filter(stage, bytes)
          guard let result = reply.first, result <= 1, reply.count <= 32768 else {
            throw TerminalIssue.guest
          }
          bytes = Data(reply.dropFirst())
          if result == 1 {
            status = 1
            break
          }
        } else if stage == "upper" || stage == "lower" {
          bytes = Data(
            bytes.map { byte in
              if stage == "upper" && (97...122).contains(byte) { return byte - 32 }
              if stage == "lower" && (65...90).contains(byte) { return byte + 32 }
              return byte
            })
        } else if ["sort", "reverse", "count"].contains(stage) || stage.hasPrefix("cut") {
          var rows = bytes.split(separator: 10, omittingEmptySubsequences: false)
          if bytes.isEmpty || bytes.last == 10 { rows.removeLast() }
          guard rows.count <= 4096 else { throw TerminalIssue.budget }
          bytes = Data()
          if stage == "count" {
            var start = 0
            while start < rows.count {
              var end = start + 1
              while end < rows.count && rows[end] == rows[start] { end += 1 }
              bytes.append(contentsOf: String(end - start).utf8)
              bytes.append(32)
              bytes.append(rows[start])
              bytes.append(10)
              start = end
            }
          } else if let delimiter = stage.utf8.dropFirst(3).first, stage.hasPrefix("cut"),
            let field = Int(stage.dropFirst(4))
          {
            for row in rows {
              let fields = row.split(separator: delimiter, omittingEmptySubsequences: false)
              if fields.count == 1 {
                bytes.append(row)
              } else if field <= fields.count {
                bytes.append(fields[field - 1])
              }
              bytes.append(10)
            }
          } else {
            for row in rows.sorted(by: {
              stage == "reverse"
                ? $1.lexicographicallyPrecedes($0) : $0.lexicographicallyPrecedes($1)
            }) {
              bytes.append(row)
              bytes.append(10)
            }
          }
        } else {
          bytes = try filter(stage, bytes)
        }
        guard bytes.count <= DraftShelf.byteLimit, ContinuousClock.now < deadline else {
          throw TerminalIssue.budget
        }
        status = stage.hasPrefix("g") && bytes.isEmpty ? 1 : 0
      }
      try Task.checkCancellation()
      guard let output = String(data: bytes, encoding: .utf8) else { throw TerminalIssue.guest }
      guard ContinuousClock.now < deadline else { throw TerminalIssue.budget }
      let visible = output.unicodeScalars.filter {
        !$0.properties.isBidiControl
          && ($0.value == 9 || $0.value == 10 || $0.value >= 32 && !(127...159).contains($0.value))
      }
      return (String(visible), status)
    }
  }
#endif
