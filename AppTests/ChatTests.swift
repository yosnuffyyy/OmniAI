import CryptoKit
import XCTest

@testable import OmniAI

@MainActor private final class TestPolicy: ChatPolicy {
  var canUseCloud = false
  func authorizeChat() async throws {
    guard canUseCloud else { throw ChatIssue.blocked }
  }
}

private actor SyntheticTransport: ChatTransport {
  private(set) var calls = 0
  private(set) var lastMessages: [String] = []
  func stream(
    _ payload: ChatPayload, provider: Provider, key: String,
    receive: @Sendable (String) async throws -> Void
  ) async throws {
    calls += 1
    lastMessages = payload.messages.map(\.content)
    if key == "synthetic-denied" { throw ChatIssue.denied }
    if payload.messages.last?.content == "pause" {
      try await receive("Partial")
      try await Task.sleep(for: .seconds(20))
    } else {
      try await receive("Hello ")
      try await receive("world")
    }
  }
}

final class ChatTests: XCTestCase {
  @MainActor func testChatLifecycle() async throws {
    let policy = TestPolicy()
    let transport = SyntheticTransport()
    let keys = ProviderKeys(service: "OmniAI.Test." + UUID().uuidString)
    let chat = LiveChat(transport: transport, keys: keys)
    let model = try XCTUnwrap(Provider.deepSeek.models.first)
    let first = UUID().uuidString
    let second = UUID().uuidString
    chat.connect(.deepSeek, model: model, supplied: first, remember: true, session: policy)
    XCTAssertFalse(chat.busy)
    let calls = await transport.calls
    XCTAssertEqual(calls, 0)
    policy.canUseCloud = true

    for value in [first, second] {
      chat.connect(.deepSeek, model: model, supplied: value, remember: true, session: policy)
      await chat.operation?.value
      XCTAssertTrue(chat.provider == .deepSeek, chat.notice ?? "Connection failed")
      let stored = try await keys.read(.deepSeek)
      XCTAssertTrue(stored == value)
    }
    chat.connect(
      .deepSeek, model: model, supplied: "synthetic-denied", remember: true, session: policy)
    await chat.operation?.value
    XCTAssertEqual(chat.notice, ChatIssue.denied.rawValue)
    let preserved = try await keys.read(.deepSeek)
    XCTAssertTrue(preserved == second)
    do {
      _ = try await keys.read(.openAI)
      XCTFail("Credential scope mismatch")
    } catch ChatIssue.key {}
    chat.disconnect()
    chat.connect(.deepSeek, model: model, supplied: nil, remember: false, session: policy)
    await chat.operation?.value
    XCTAssertTrue(chat.send("example", session: policy))
    await chat.operation?.value
    XCTAssertEqual(chat.turns.last?.answer.text, "Hello world")
    XCTAssertTrue(chat.turns.last?.answer.state == .completed)
    XCTAssertTrue(chat.send("pause", session: policy))
    let pending = chat.operation
    for _ in 0..<100 {
      if chat.turns.last?.answer.text == "Partial" { break }
      try await Task.sleep(for: .milliseconds(20))
    }
    chat.stop()
    await pending?.value
    XCTAssertTrue(chat.turns.last?.answer.state == .stopped)
    XCTAssertEqual(chat.turns.last?.answer.text, "Partial")
    let snapshot = try XCTUnwrap(chat.snapshot)
    var shelf = DraftShelf()
    XCTAssertNotNil(shelf.saveChat(snapshot, replacing: nil))
    let file = VaultFile(
      file: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: file.file) }
    let root = SymmetricKey(size: .bits256)
    try file.write(shelf, key: root)
    let recovered = try XCTUnwrap(file.read(key: root).entries.first)
    chat.disconnect()
    XCTAssertFalse(chat.resume(recovered))
    chat.connect(.deepSeek, model: model, supplied: nil, remember: false, session: policy)
    await chat.operation?.value
    let before = await transport.calls
    XCTAssertTrue(chat.resume(recovered))
    let after = await transport.calls
    XCTAssertEqual(before, after)
    XCTAssertEqual(chat.turns.count, 2)
    XCTAssertTrue(chat.turns.last?.answer.state == .stopped)
    XCTAssertTrue(chat.send("continue", session: policy))
    await chat.operation?.value
    let context = await transport.lastMessages
    XCTAssertEqual(context, ["example", "Hello world", "continue"])
    policy.canUseCloud = false
    XCTAssertFalse(chat.send("blocked", session: policy))
    chat.remove(.deepSeek)
    await chat.operation?.value
    XCTAssertTrue(chat.turns.isEmpty)
    do {
      _ = try await keys.read(.deepSeek)
      XCTFail("Key remained after removal")
    } catch ChatIssue.key {}
  }
}
