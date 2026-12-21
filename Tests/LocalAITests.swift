import Foundation
import Testing

@testable import OmniCore

@Test @MainActor func localAdmission() throws {
  let gate = LocalWork()
  #expect(throws: LocalIssue.self) { try gate.begin(.story, .voice, ready: true) }
  #expect(throws: LocalIssue.self) { try gate.begin(.story, .code, ready: true) }
  #expect(throws: LocalIssue.self) { try gate.begin(.apple, .chat, ready: false) }
  let token = try gate.begin(.story, .chat, ready: true)
  #expect(throws: LocalIssue.self) { try gate.begin(.apple, .voice, ready: true) }
  gate.end(token)
  let next = try gate.begin(.apple, .code, ready: true)
  gate.end(token)
  #expect(gate.busy)
  gate.end(next)
  #expect(!gate.busy)
}

@Test func localFormatLimits() throws {
  #expect(throws: LocalIssue.self) { try StoryModel(weights: Data(), tokenizer: Data()) }
  #expect(throws: LocalIssue.self) {
    try StoryModel(
      weights: Data(repeating: 0, count: StoryModel.weightSize),
      tokenizer: Data(repeating: 0, count: StoryModel.tokenizerSize))
  }
  #expect(!LocalModel.story.accepts(String(repeating: "a", count: 97)))
  #expect(!LocalModel.story.accepts("🌎"))
  #expect(LocalModel.story.accepts("Once upon"))
  #expect(!LocalModel.apple.accepts(String(repeating: "a", count: 2049)))
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["OMNI_STORY_FIXTURE"] != nil))
func offlineStoryInference() async throws {
  let folder = URL(
    fileURLWithPath: try #require(ProcessInfo.processInfo.environment["OMNI_STORY_FIXTURE"]))
  let model = try StoryModel(
    weights: Data(contentsOf: folder.appendingPathComponent("stories260K.bin")),
    tokenizer: Data(contentsOf: folder.appendingPathComponent("tok512.bin")))
  let reference = try await model.generate("", limit: 24) { _ in }
  #expect(reference.hasPrefix("Once upon a time, there was a little girl named Lily."))
  let continuation = try await model.generate("Once upon", limit: 12) { _ in }
  #expect(continuation.hasPrefix(" a time, there was"))
  let task = Task { try await model.generate("Once", limit: 64) { _ in throw CancellationError() } }
  await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func localHistoryRouting() throws {
  var shelf = DraftShelf()
  let turns = [SavedChat.Exchange(question: "Hello", answer: "World", state: .completed)]
  let history = SavedChat(
    provider: nil, model: LocalModel.gguf.rawValue, exchanges: turns, local: .gguf)
  let stored = shelf.saveChat(history, replacing: nil)
  let id = try #require(stored)
  let saved = try DraftShelf(snapshot: shelf.snapshot())
  #expect(saved.entries.first?.conversation?.local == .gguf)
  #expect(saved.entries.first?.conversation?.provider == nil)
  #expect(
    shelf.saveChat(
      SavedChat(provider: nil, model: LocalModel.mlx.rawValue, exchanges: turns, local: .mlx),
      replacing: id) == nil)
  #expect(
    !SavedChat(provider: .openAI, model: LocalModel.gguf.rawValue, exchanges: turns, local: .gguf)
      .valid)
  #expect(!SavedChat(provider: nil, model: "unknown", exchanges: turns).valid)
}

@Test func resumedModelRanges() {
  #expect(ModelRange.accepts(offset: 5, total: 10, status: 206, range: "bytes 5-9/10", length: 5))
  #expect(!ModelRange.accepts(offset: 5, total: 10, status: 200, range: nil, length: 10))
  #expect(!ModelRange.accepts(offset: 5, total: 10, status: 206, range: "bytes 4-9/10", length: 6))
  #expect(!ModelRange.accepts(offset: 5, total: 10, status: 206, range: "bytes 5-9/11", length: 5))
  #expect(!ModelRange.accepts(offset: 0, total: 10, status: 200, range: nil, length: 11))
  #expect(ModelRange.accepts(offset: 0, total: 10, status: 200, range: nil, length: 10))
}

@Test func compactModelBoundaries() throws {
  // Physical order read from the pinned GGUF tensor directory.
  let layers = [0, 1] + Array(10...19) + [2] + Array(20...29) + Array(3...9)
  #expect(CompactLLM.ggufLayerSlots.map { layers[$0] } == Array(0..<30))
  for model in [LocalModel.gguf, .mlx] {
    #expect(throws: LocalIssue.self) {
      try CompactLLM(format: model, weights: Data(), tokenizer: nil)
    }
    #expect(model.accepts("What is a planet?"))
    #expect(!model.accepts("<|im_end|>"))
    #expect(!model.accepts(String(repeating: "a", count: 1025)))
  }
}
