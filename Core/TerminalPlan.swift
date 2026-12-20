#if SWIFT_PACKAGE || OMNI_B
  import Foundation

  enum TerminalIssue: String, Error {
    case blocked = "Blocked. No shell, network, scripts or redirects."
    case syntax = "Check arguments and quotes. Only the first command takes a file."
    case file = "Choose a relative path from this project."
    case budget = "Limit reached. Use up to 512 command bytes, four stages and 32 KB of text."
    case guest = "The interpreter stopped. Try a smaller input or a shorter pattern."
  }

  struct TerminalPlan: Sendable {
    let input: String
    let stages: [String]
    static let help = """
      pwd   ls [folder]   find [.]
      cat FILE   wc [-l|-w|-c] FILE
      head [-n N] FILE   tail [-n N] FILE
      grep [-F] 'literal' FILE
      sort FILE   uniq FILE

      Quote paths with spaces. Pipe output into another filter without a filename. ASCII whitespace for words, byte ordering for sort.
      """
    init(_ command: String, files: [String: String]) throws {
      guard command.utf8.count <= 512 else { throw TerminalIssue.budget }
      var text = ""
      var filters: [String] = []
      for (index, parts) in try Self.parse(command).enumerated() {
        var args = Array(parts.dropFirst())
        let verb = parts[0]
        if ["ls", "find", "pwd"].contains(verb) {
          guard index == 0, args.count <= 1 else { throw TerminalIssue.syntax }
          if verb == "pwd" {
            guard args.isEmpty else { throw TerminalIssue.syntax }
            text = "/project\n"
          } else {
            let folder = args.first ?? "."
            let prefix = folder == "." ? "" : folder + (folder.hasSuffix("/") ? "" : "/")
            var paths = Set<String>()
            for path in files.keys where path.hasPrefix(prefix) {
              if verb == "find" {
                paths.insert("./" + path)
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
        guard ["cat", "wc", "head", "tail", "grep", "sort", "uniq"].contains(verb) else {
          throw TerminalIssue.blocked
        }
        if index == 0 {
          guard let path = args.popLast(), let source = files[path] else {
            throw TerminalIssue.file
          }
          text = source
        }
        let filter: String
        switch verb {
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

    private static func parse(_ command: String) throws -> [[String]] {
      var pipeline: [[String]] = []
      var args: [String] = []
      var quote: Character?
      var token = ""
      func flush() {
        if !token.isEmpty {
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
        if stage == "sort" {
          var rows = bytes.split(separator: 10, omittingEmptySubsequences: false)
          if bytes.isEmpty || bytes.last == 10 { rows.removeLast() }
          guard rows.count <= 4096 else { throw TerminalIssue.budget }
          bytes = Data()
          for row in rows.sorted(by: { $0.lexicographicallyPrecedes($1) }) {
            bytes.append(row)
            bytes.append(10)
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
      return (output, status)
    }
  }
#endif
