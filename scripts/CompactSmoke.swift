import Foundation

private actor Answer {
  var value = ""
  func append(_ text: String) { value += text }
}

@main struct CompactSmoke {
  static func main() async throws {
    for model in [LocalModel.gguf, .mlx] {
      if CommandLine.arguments.contains("--manifest") {
        for asset in model.assets {
          guard let url = asset.url else { throw LocalIssue.invalid }
          print(url.absoluteString, asset.name, asset.size, asset.hash)
        }
      } else {
        try await verify(model)
      }
    }
  }
  static func verify(_ model: LocalModel) async throws {
    func read(_ i: Int) throws -> Data {
      try Data(contentsOf: URL(fileURLWithPath: model.assets[i].name))
    }
    let decoder = try CompactLLM(
      format: model, weights: read(0), tokenizer: model == .mlx ? read(1) : nil)
    let result = Answer()
    try await decoder.stream("What is the capital of France?", history: [], limit: 16) {
      await result.append($0)
    }
    let answer = await result.value
    let report = model.rawValue + " " + answer.debugDescription + "\n"
    try FileHandle.standardOutput.write(contentsOf: Data(report.utf8))
    guard answer.contains("Paris") else { throw LocalIssue.failed }
  }
}
