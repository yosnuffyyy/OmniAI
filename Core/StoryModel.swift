import Foundation

/// CPU-only, fixed-shape decoder for the pinned stories260K checkpoint.
/// 5 blocks, eight query heads sharing four KV heads, width 64, SwiGLU width 172.
struct StoryModel: Sendable {
  static let weightSize = 1_056_540
  static let tokenizerSize = 6227
  private let weights: [Float]
  private let pieces: [String]
  private let scores: [Float]
  private let ids: [String: Int]

  init(weights data: Data, tokenizer: Data) throws {
    guard data.count == Self.weightSize, tokenizer.count == Self.tokenizerSize else {
      throw LocalIssue.invalid
    }
    func word(_ bytes: Data, _ offset: Int) -> UInt32 {
      bytes.withUnsafeBytes {
        UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
      }
    }
    guard (0..<7).map({ word(data, $0 * 4) }) == [64, 172, 5, 8, 4, 512, 512],
      word(tokenizer, 0) == 7
    else { throw LocalIssue.invalid }
    var vocab: [String] = []
    var scores: [Float] = []
    var lookup: [String: Int] = [:]
    var pos = 4
    for i in 0..<512 {
      guard pos + 8 <= tokenizer.count else { throw LocalIssue.invalid }
      let score = Float(bitPattern: word(tokenizer, pos))
      let length = Int(word(tokenizer, pos + 4))
      pos += 8
      guard score.isFinite, (1...7).contains(length), pos + length <= tokenizer.count,
        let piece = String(data: tokenizer.subdata(in: pos..<(pos + length)), encoding: .utf8)
      else { throw LocalIssue.invalid }
      vocab.append(piece)
      scores.append(score)
      if i >= 259 { lookup[piece] = i }
      pos += length
    }
    guard pos == tokenizer.count else { throw LocalIssue.invalid }
    pieces = vocab
    ids = lookup
    self.scores = scores
    weights = data.withUnsafeBytes { raw in
      stride(from: 28, to: raw.count, by: 4).map {
        Float(
          bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: $0, as: UInt32.self)))
      }
    }
    guard weights.allSatisfy(\.isFinite) else { throw LocalIssue.invalid }
  }

  private func encode(_ text: String) throws -> [Int] {
    guard !text.isEmpty else { return [1] }
    guard LocalModel.story.accepts(text) else { throw LocalIssue.input }
    var tokens = (" " + text).utf8.map { ids[String(UnicodeScalar($0))] ?? Int($0) + 3 }
    while tokens.count > 1 {
      var best = -Float.infinity
      var index = 0
      var merged = 0
      for i in 1..<tokens.count {
        if let id = ids[pieces[tokens[i - 1]] + pieces[tokens[i]]], scores[id] > best {
          best = scores[id]
          index = i
          merged = id
        }
      }
      if merged == 0 { break }
      tokens[index - 1] = merged
      tokens.remove(at: index)
    }
    return [1] + tokens
  }

  private func project(_ x: [Float], _ start: Int, _ rows: Int) -> [Float] {
    var result = [Float](repeating: 0, count: rows)
    for row in 0..<rows {
      let offset = start + row * x.count
      var sum: Float = 0
      for i in x.indices { sum += weights[offset + i] * x[i] }
      result[row] = sum
    }
    return result
  }
  private func norm(_ x: [Float], _ start: Int) -> [Float] {
    let scale = 1 / (x.reduce(Float(0)) { $0 + $1 * $1 } / 64 + 0.00001).squareRoot()
    return x.indices.map { x[$0] * scale * weights[start + $0] }
  }

  private func attend(_ query: [Float], keys: [[Float]], values: [[Float]]) -> [Float] {
    var result = [Float](repeating: 0, count: 64)
    for head in 0..<8 {
      let q = head * 8
      let kv = (head / 2) * 8
      var logits = [Float](repeating: 0, count: keys.count)
      for t in keys.indices {
        for j in 0..<8 { logits[t] += query[q + j] * keys[t][kv + j] }
        logits[t] /= Float(8).squareRoot()
      }
      let top = logits.max() ?? 0
      let probs = logits.map { exp($0 - top) }
      let total = probs.reduce(0, +)
      for t in probs.indices {
        for j in 0..<8 { result[q + j] += probs[t] / total * values[t][kv + j] }
      }
    }
    return result
  }

  func generate(_ prompt: String, limit: Int, emit: @Sendable (String) async throws -> Void)
    async throws -> String
  {
    guard (1...64).contains(limit) else { throw LocalIssue.input }
    let input = try encode(prompt)
    var keys = [[[Float]]](repeating: [], count: 5)
    var values = keys
    var token = 1
    var output = ""
    for position in 0..<(input.count + limit - 1) {
      try Task.checkCancellation()
      var x = Array(weights[token * 64..<(token + 1) * 64])
      for layer in 0..<5 {
        let a = norm(x, 32768 + layer * 64)
        var q = project(a, 33088 + layer * 4096, 64)
        var k = project(a, 53568 + layer * 2048, 32)
        for i in stride(from: 0, to: 64, by: 2) {
          let angle = Float(position) / pow(10000, Float(i % 8) / 8)
          let c = cos(angle)
          let s = sin(angle)
          (q[i], q[i + 1]) = (q[i] * c - q[i + 1] * s, q[i] * s + q[i + 1] * c)
          if i < 32 { (k[i], k[i + 1]) = (k[i] * c - k[i + 1] * s, k[i] * s + k[i + 1] * c) }
        }
        keys[layer].append(k)
        values[layer].append(project(a, 63808 + layer * 2048, 32))
        let attention = attend(q, keys: keys[layer], values: values[layer])
        let residual = project(attention, 74048 + layer * 4096, 64)
        for i in x.indices { x[i] += residual[i] }
        let h = norm(x, 94528 + layer * 64)
        var gate = project(h, 94848 + layer * 11008, 172)
        let up = project(h, 204928 + layer * 11008, 172)
        for i in gate.indices { gate[i] = gate[i] / (1 + exp(-gate[i])) * up[i] }
        let down = project(gate, 149888 + layer * 11008, 64)
        for i in x.indices { x[i] += down[i] }
      }
      if position + 1 < input.count {
        token = input[position + 1]
        continue
      }
      let logits = project(norm(x, 259968), 0, 512)
      guard let next = logits.indices.max(by: { logits[$0] < logits[$1] }), logits[next].isFinite
      else { throw LocalIssue.failed }
      if next <= 2 { break }
      var piece = pieces[next]
      if token == 1 && piece.first == " " { piece.removeFirst() }
      if !piece.isEmpty {
        try Task.checkCancellation()
        try await emit(piece)
        output += piece
      }
      token = next
    }
    return output
  }
}
