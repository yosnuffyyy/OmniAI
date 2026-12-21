import Foundation

/// Byte-level BPE for the two pinned SmolLM2 exports. Never execute a model-supplied chat template.
struct CompactTokenizer: Sendable {
  private let vocabulary: [String: Int]
  private let ranks: [String: Int]
  private let bytes: [[UInt8]]
  private let alphabet: [String]

  init(gguf: Data?, json: Data?) throws {
    var words: [String: Int] = [:]
    var merges: [String: Int] = [:]
    if let data = gguf {
      // Exact offsets in the SHA-256 pinned v3 file. Each UTF-8 string has a UInt64 size.
      func table(_ start: Int, _ count: Int, _ receive: (String, Int) throws -> Void) throws {
        var offset = start
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
          for i in 0..<count {
            guard offset + 8 <= raw.count else { throw LocalIssue.invalid }
            let n = raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self)
            offset += 8
            guard n <= 4096, offset + Int(n) <= raw.count,
              let word = String(bytes: raw[offset..<(offset + Int(n))], encoding: .utf8)
            else { throw LocalIssue.invalid }
            try receive(word, i)
            offset += Int(n)
          }
        }
      }
      try table(1107, 49152) { words[$0] = $1 }
      try table(960195, 48900) { merges[$0] = $1 }
    } else if let json, let object = try JSONSerialization.jsonObject(with: json) as? [String: Any],
      let model = object["model"] as? [String: Any], let vocab = model["vocab"] as? [String: Int],
      let pairs = model["merges"] as? [[String]]
    {
      words = vocab
      for (i, pair) in pairs.enumerated() { merges[pair.joined(separator: " ")] = i }
    }
    guard words.count == 49152, merges.count == 48900, words["<|im_start|>"] == 1,
      words["<|im_end|>"] == 2
    else { throw LocalIssue.invalid }
    vocabulary = words
    ranks = merges
    var letters: [String] = []
    var inverse: [UnicodeScalar: UInt8] = [:]
    var extra = 256
    for i in 0..<256 {
      let normal = (33...126).contains(i) || (161...172).contains(i) || i >= 174
      guard let c = UnicodeScalar(normal ? i : extra) else { throw LocalIssue.invalid }
      if !normal { extra += 1 }
      inverse[c] = UInt8(i)
      letters.append(String(c))
    }
    alphabet = letters
    var values = [[UInt8]](repeating: [], count: 49152)
    for (word, id) in words {
      guard values.indices.contains(id) else { throw LocalIssue.invalid }
      values[id] = word.unicodeScalars.compactMap { inverse[$0] }
    }
    bytes = values
  }

  func piece(_ id: Int) -> [UInt8] { bytes[id] }

  func encode(_ text: String) throws -> [Int] {
    let regex = try NSRegularExpression(
      pattern: #"'s|'t|'re|'ve|'m|'ll|'d| ?\p{L}+|\p{N}| ?[^\s\p{L}\p{N}]+|\s+(?!\S)|\s+"#)
    var result: [Int] = []
    for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      guard let range = Range(match.range, in: text) else { throw LocalIssue.input }
      var symbols = text[range].utf8.map { alphabet[Int($0)] }
      while symbols.count > 1 {
        var best = Int.max
        var at = 0
        for i in 1..<symbols.count {
          if let rank = ranks[symbols[i - 1] + " " + symbols[i]], rank < best {
            best = rank
            at = i
          }
        }
        if at == 0 { break }
        let tail = symbols.remove(at: at)
        symbols[at - 1] += tail
      }
      for symbol in symbols {
        guard let id = vocabulary[symbol], id >= 17 else { throw LocalIssue.input }
        result.append(id)
      }
    }
    return result
  }
  func conversation(_ input: String, history: [(String, String)]) throws -> [Int] {
    func turn(_ role: String, _ text: String) throws -> [Int] {
      [1] + (try encode(role + "\n" + text)) + [2] + (try encode("\n"))
    }
    let start = try turn(
      "system", "You are a helpful AI assistant named SmolLM, trained by Hugging Face")
    var current = try turn("user", input) + [1] + encode("assistant\n")
    guard start.count + current.count <= 384 else { throw LocalIssue.input }
    for (question, answer) in history.suffix(3).reversed() {
      guard question.utf8.count + answer.utf8.count <= 2048 else { break }
      let prior = try turn("user", question) + turn("assistant", answer)
      if start.count + prior.count + current.count > 384 { break }
      current = prior + current
    }
    return start + current
  }
}
