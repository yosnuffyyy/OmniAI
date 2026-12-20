#if canImport(Darwin)
  import CryptoKit
  import Foundation
  import zlib

  /// Standalone Git v2 bundle. SHA-1 is used only for Git wire compatibility.
  /// Vault confidentiality and authentication are independent of Git identifiers.
  struct GitBundle {
    private var objects = Data()
    private var seen = Set<Data>()
    private func digest(_ bytes: Data) -> Data { Data(Insecure.SHA1.hash(data: bytes)) }
    private func hex(_ bytes: Data) -> String { bytes.map { String(format: "%02x", $0) }.joined() }

    private mutating func object(_ kind: Int, _ bytes: Data) throws -> Data {
      let type = ["", "commit", "tree", "blob"][kind]
      let id = digest(Data("\(type) \(bytes.count)\0".utf8) + bytes)
      guard seen.insert(id).inserted else { return id }
      var size = bytes.count
      var next = (kind << 4) | (size & 15)
      size >>= 4
      while size > 0 {
        objects.append(UInt8(next | 128))
        next = size & 127
        size >>= 7
      }
      objects.append(UInt8(next))
      var count = compressBound(uLong(bytes.count))
      var output = [UInt8](repeating: 0, count: Int(count))
      let result = bytes.withUnsafeBytes { source in
        compress2(
          &output, &count, source.bindMemory(to: Bytef.self).baseAddress, uLong(bytes.count),
          Z_DEFAULT_COMPRESSION)
      }
      guard result == Z_OK else { throw ProjectIssue.history }
      objects.append(contentsOf: output.prefix(Int(count)))
      return id
    }

    private mutating func tree(_ files: [String: String]) throws -> Data {
      var children: [String: [String: String]] = [:]
      var entries: [String: Data] = [:]
      for (path, text) in files {
        let parts = path.split(separator: "/", maxSplits: 1)
        if parts.count == 1 {
          entries[path] = try object(3, Data(text.utf8))
        } else {
          children[String(parts[0]) + "/", default: [:]][String(parts[1])] = text
        }
      }
      for (name, contents) in children { entries[name] = try tree(contents) }
      var bytes = Data()
      for key in entries.keys.sorted(by: { $0.utf8.lexicographicallyPrecedes($1.utf8) }) {
        guard let id = entries[key] else { throw ProjectIssue.history }
        let header = key.hasSuffix("/") ? "40000 " + key.dropLast() : "100644 " + key
        bytes.append(contentsOf: header.utf8)
        bytes.append(0)
        bytes.append(id)
      }
      return try object(2, bytes)
    }

    static func export(_ project: CodeProject) throws -> Data {
      try project.validateArchive()
      var pack = GitBundle()
      var head = ""
      for item in project.commits {
        try Task.checkCancellation()
        let tree = try pack.tree(item.files)
        let author = "OmniCode <local@omnicode.invalid> \(item.timestamp) +0000"
        var commit = "tree \(pack.hex(tree))\n"
        if !head.isEmpty { commit += "parent \(head)\n" }
        commit += "author \(author)\ncommitter \(author)\n\n\(item.message)\n"
        let id = try pack.object(1, Data(commit.utf8))
        head = pack.hex(id)
      }
      guard !head.isEmpty else { throw ProjectIssue.history }
      var data = Data("PACK".utf8)
      for value in [UInt32(2), UInt32(pack.seen.count)] {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
      }
      data.append(pack.objects)
      data.append(pack.digest(data))
      return Data("# v2 git bundle\n\(head) refs/heads/main\n\(head) HEAD\n\n".utf8) + data
    }
  }
#endif
