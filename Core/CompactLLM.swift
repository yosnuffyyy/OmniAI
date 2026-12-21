import Foundation

/// Fixed-shape 135M Llama decoder. The store authenticates the exact file digests before loading.
struct CompactLLM: Sendable {
  typealias Vector = [Float]
  typealias Product = @Sendable (Vector, Vector) -> Vector
  private struct Layer: Sendable {
    let norm, query, key, value, out, post, gate, up, down: Vector
  }
  private let tokenizer: CompactTokenizer
  private let embed, finalNorm: Vector
  private let layers: [Layer]
  private let product: Product
  private let splitRotary: Bool

  // This GGUF revision sorts tensor names lexically (blk.10 precedes blk.2).
  // MLX resolves tensors by name and ignores the GGUF byte offsets.
  static let ggufLayerSlots: [Int] = {
    var slots = Array(repeating: 0, count: 30)
    let fileOrder = slots.indices.sorted { String($0) < String($1) }
    for (slot, layer) in fileOrder.enumerated() { slots[layer] = slot }
    return slots
  }()

  init(
    format: LocalModel, weights: Data, tokenizer json: Data?,
    product: @escaping Product = { Self.cpu($0, $1) }
  ) throws {
    guard format.compact, weights.count == (format == .gguf ? 144_811_360 : 143_030_401) else {
      throw LocalIssue.invalid
    }
    self.product = product
    splitRotary = format == .mlx
    tokenizer = try CompactTokenizer(gguf: format == .gguf ? weights : nil, json: json)
    let reader = try Tensors(weights, mlx: format == .mlx)
    embed = try reader.get("model.embed_tokens", 0, 49152 * 576)
    finalNorm = try reader.get("model.norm", 143_023_104, 576)
    var blocks: [Layer] = []
    for i in 0..<30 {
      try Task.checkCancellation()
      let name = "model.layers.\(i)."
      let offset = 30_081_024 + Self.ggufLayerSlots[i] * 3_764_736
      blocks.append(
        try Layer(
          norm: reader.get(name + "input_layernorm", offset, 576),
          query: reader.get(name + "self_attn.q_proj", offset + 3_294_720, 576 * 576),
          key: reader.get(name + "self_attn.k_proj", offset + 2_824_704, 192 * 576),
          value: reader.get(name + "self_attn.v_proj", offset + 3_647_232, 192 * 576),
          out: reader.get(name + "self_attn.o_proj", offset + 2_942_208, 576 * 576),
          post: reader.get(name + "post_attention_layernorm", offset + 2_822_400, 576),
          gate: reader.get(name + "mlp.gate_proj", offset + 942336, 1536 * 576),
          up: reader.get(name + "mlp.up_proj", offset + 1_882_368, 1536 * 576),
          down: reader.get(name + "mlp.down_proj", offset + 2304, 1536 * 576)))
    }
    layers = blocks
  }

  static func cpu(_ matrix: Vector, _ input: Vector) -> Vector {
    let width = input.count
    var output = Vector(repeating: 0, count: matrix.count / width)
    for row in output.indices {
      var sum: Float = 0
      for i in input.indices { sum += matrix[row * width + i] * input[i] }
      output[row] = sum
    }
    return output
  }

  private func norm(_ x: Vector, _ scale: Vector) -> Vector {
    let factor = 1 / (x.reduce(Float(0)) { $0 + $1 * $1 } / 576 + 0.00001).squareRoot()
    return x.indices.map { x[$0] * factor * scale[$0] }
  }

  private func rotate(_ vector: inout Vector, position: Int) {
    for i in 0..<32 {
      let angle = Float(position) / pow(100000, Float(i) / 32)
      let c = cos(angle)
      let s = sin(angle)
      for head in stride(from: 0, to: vector.count, by: 64) {
        let a = head + (splitRotary ? i : i * 2)
        let b = a + (splitRotary ? 32 : 1)
        let x = vector[a]
        let y = vector[b]
        vector[a] = x * c - y * s
        vector[b] = x * s + y * c
      }
    }
  }

  private func attend(_ q: Vector, _ keys: [Vector], _ values: [Vector]) -> Vector {
    var result = Vector(repeating: 0, count: 576)
    for head in 0..<9 {
      let a = head * 64
      let b = (head / 3) * 64
      var scores = Vector(repeating: 0, count: keys.count)
      for t in keys.indices {
        var sum: Float = 0
        for j in 0..<64 { sum += q[a + j] * keys[t][b + j] }
        scores[t] = sum / 8
      }
      let high = scores.max() ?? 0
      let probs = scores.map { exp($0 - high) }
      let total = probs.reduce(0, +)
      for t in keys.indices {
        let p = probs[t] / total
        for j in 0..<64 { result[a + j] += values[t][b + j] * p }
      }
    }
    return result
  }

  func stream(
    _ question: String, history: [(String, String)], limit: Int = 96,
    emit: @Sendable (String) async throws -> Void
  ) async throws {
    guard LocalModel.gguf.accepts(question), (1...96).contains(limit) else {
      throw LocalIssue.input
    }
    let input = try tokenizer.conversation(question, history: history)
    var keys = [[Vector]](repeating: [], count: 30)
    var values = keys
    var token = 1
    var buffer: [UInt8] = []
    var produced = false
    for position in 0..<(input.count + limit - 1) {
      if position < input.count { token = input[position] }
      var x = Array(embed[token * 576..<(token + 1) * 576])
      for (i, layer) in layers.enumerated() {
        try Task.checkCancellation()
        let a = norm(x, layer.norm)
        var query = product(layer.query, a)
        var key = product(layer.key, a)
        rotate(&query, position: position)
        rotate(&key, position: position)
        keys[i].append(key)
        values[i].append(product(layer.value, a))
        let out = product(layer.out, attend(query, keys[i], values[i]))
        for j in x.indices { x[j] += out[j] }
        let f = norm(x, layer.post)
        var gate = product(layer.gate, f)
        let up = product(layer.up, f)
        for j in gate.indices { gate[j] = gate[j] / (1 + exp(-gate[j])) * up[j] }
        let down = product(layer.down, gate)
        for j in x.indices { x[j] += down[j] }
      }
      if position + 1 < input.count { continue }
      let logits = product(embed, norm(x, finalNorm))
      guard let next = logits.indices.max(by: { logits[$0] < logits[$1] }), logits[next].isFinite
      else { throw LocalIssue.failed }
      if next < 17 { break }
      token = next
      buffer += tokenizer.piece(next)
      if let text = String(bytes: buffer, encoding: .utf8) {
        try Task.checkCancellation()
        try await emit(text)
        produced = true
        buffer.removeAll(keepingCapacity: true)
      }
    }
    if !produced { throw LocalIssue.failed }
  }
}

private struct Tensors {
  let data: Data
  let table: [String: Any]?
  let base: Int
  init(_ weights: Data, mlx: Bool) throws {
    data = weights
    if mlx {
      let n = weights.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }
      guard n < 1_000_000,
        let dict = try JSONSerialization.jsonObject(with: weights.subdata(in: 8..<(8 + Int(n))))
          as? [String: Any]
      else { throw LocalIssue.invalid }
      base = Int(n) + 8
      table = dict
    } else {
      guard weights.starts(with: [71, 71, 85, 70, 3, 0, 0, 0]) else { throw LocalIssue.invalid }
      base = 1_785_952
      table = nil
    }
  }

  private func offset(_ name: String, _ kind: String, _ size: Int) throws -> Int {
    guard let tensor = table?[name] as? [String: Any], tensor["dtype"] as? String == kind,
      let range = tensor["data_offsets"] as? [Int], range.count == 2, range[0] >= 0,
      range[1] <= data.count - base, range[1] > range[0], range[1] - range[0] == size
    else { throw LocalIssue.invalid }
    return base + range[0]
  }

  func get(_ name: String, _ relative: Int, _ count: Int) throws -> [Float] {
    let norm = count == 576
    let mlx = table != nil
    let start =
      mlx
      ? try offset(name + ".weight", norm ? "F16" : "U32", norm ? count * 2 : count)
      : base + relative
    let scales = mlx && !norm ? try offset(name + ".scales", "F16", count / 32) : 0
    let biases = mlx && !norm ? try offset(name + ".biases", "F16", count / 32) : 0
    guard mlx || start + (norm ? count * 4 : count / 32 * 34) <= data.count else {
      throw LocalIssue.invalid
    }
    var result = [Float](repeating: 0, count: count)
    try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
      func half(_ i: Int) -> Float {
        Float(Float16(bitPattern: raw.loadUnaligned(fromByteOffset: i, as: UInt16.self)))
      }
      if norm {
        for i in result.indices {
          result[i] =
            mlx
            ? half(start + i * 2) : raw.loadUnaligned(fromByteOffset: start + i * 4, as: Float.self)
        }
      } else {
        let group = mlx ? 64 : 32
        for i in stride(from: 0, to: count, by: group) {
          if i.isMultiple(of: 262144) { try Task.checkCancellation() }
          let block = start + i / 32 * 34
          let scale = half(mlx ? scales + i / 32 : block)
          let bias = mlx ? half(biases + i / 32) : 0
          for j in 0..<group {
            let v = mlx ? Float(raw[start + i + j]) : Float(Int8(bitPattern: raw[block + 2 + j]))
            result[i + j] = v * scale + bias
          }
        }
      }
    }
    return result
  }
}
