import Foundation
import Testing

@testable import OmniCore

private func decodeStream(_ bytes: Data) throws -> String {
  var parser = ChatEvents()
  var output = ""
  for byte in bytes {
    if let chunk = try parser.feed(byte) { output += chunk }
  }
  guard parser.done else { throw ChatIssue.stream }
  return output
}

@Test func streamUnicodeAndTermination() throws {
  let text = #"data: {"choices":[{"delta":{"content":"Résumé 🌙 漢字"}}]}"#
  let stop = #"data: {"choices":[{"delta":{},"finish_reason":"stop"}]}"#
  let stream = ": ping\r\n\r\n" + text + "\r\n\r\n" + stop + "\n\ndata: [DONE]\n\n"
  #expect(try decodeStream(Data(stream.utf8)) == "Résumé 🌙 漢字")
  for bad in [
    text + "\n\n", text + "\n\ndata: [DONE]\n\n", "data: {bad}\n\n",
    "data: " + String(repeating: "x", count: 66000),
    stream.replacingOccurrences(of: "stop", with: "length"),
  ] {
    #expect(throws: ChatIssue.stream) { try decodeStream(Data(bad.utf8)) }
  }
}

@Test func chatCredentialAndModelBoundaries() throws {
  for provider in Provider.allCases {
    #expect(URL(string: provider.endpoint)?.host == provider.host)
    #expect(URL(string: provider.endpoint)?.scheme == "https")
    #expect(throws: ChatIssue.plan) { try provider.validate("sk-sp-" + "example") }
    #expect(throws: ChatIssue.key) { try provider.validate("synthetic\nheader") }
    #expect(throws: ChatIssue.request) {
      try ChatPayload(provider: provider, model: "unverified", messages: [])
    }
    let model = try #require(provider.models.first)
    let message = ChatMessage(role: .user, content: "A synthetic prompt")
    let payload = try ChatPayload(provider: provider, model: model, messages: [message])
    let encoded = try JSONEncoder().encode(payload)
    #expect(String(decoding: encoded, as: UTF8.self).contains("\"stream\":true"))
    #expect(throws: ChatIssue.size) {
      try ChatPayload(
        provider: provider, model: model, messages: Array(repeating: message, count: 40))
    }
    #if canImport(Darwin)
      let synthetic = "example-local-only"
      let request = try CompatibleTransport.request(payload, provider: provider, key: synthetic)
      #expect(request.url?.absoluteString == provider.endpoint)
      #expect(request.httpMethod == "POST")
      #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + synthetic)
      #expect(request.httpBody?.range(of: Data(synthetic.utf8)) == nil)
    #endif
  }
}

@Test func chatHTTPFailures() throws {
  try ChatIssue.check(200)
  for (code, expected) in [
    (302, ChatIssue.unavailable), (401, .denied), (403, .denied), (404, .request), (429, .quota),
    (503, .unavailable),
  ] {
    #expect(throws: expected) { try ChatIssue.check(code) }
  }
}

@Test func modelDiscoveryAndManualEntry() throws {
  let tagged = Data(
    #"{"data":[{"id":"org/fine-tune:free"},{"id":"org/fine-tune:free"},{"id":"https://unknown.invalid"},{"id":"line\nbreak"}]}"#
      .utf8)
  #expect(try ModelCatalog.parse(tagged, provider: .openRouter) == ["org/fine-tune:free"])
  let google = Data(
    #"{"models":[{"name":"models/chat-one","supportedGenerationMethods":["generateContent"]},{"name":"models/embed","supportedGenerationMethods":["embedContent"]}]}"#
      .utf8)
  #expect(try ModelCatalog.parse(google, provider: .gemini) == ["chat-one"])
  #expect(throws: ChatIssue.catalog) { try ModelCatalog.parse(Data("{}".utf8), provider: .openAI) }
  for provider in Provider.allCases {
    let messages = [ChatMessage(role: .user, content: "Synthetic")]
    let custom = try ChatPayload(
      provider: provider, model: "ft:custom/model-1.2", messages: messages)
    #expect(custom.destination == provider)
    #expect(URL(string: provider.catalog)?.host == provider.host)
    #expect(throws: ChatIssue.model) {
      try ChatPayload(provider: provider, model: "https://unknown.invalid/chat", messages: messages)
    }
    #if canImport(Darwin)
      let sample = UUID().uuidString
      let lookup = try CompatibleTransport.catalogRequest(provider, key: sample)
      #expect(lookup.url?.absoluteString == provider.catalog)
      #expect(lookup.httpBody == nil)
      let header =
        provider == .gemini
        ? "x-goog-api-key" : provider == .anthropic ? "x-api-key" : "Authorization"
      #expect(lookup.value(forHTTPHeaderField: header)?.contains(sample) == true)
      let other: Provider = provider == .qwen ? .openAI : .qwen
      #expect(throws: ChatIssue.request) {
        try CompatibleTransport.request(custom, provider: other, key: sample)
      }
    #endif
  }
}

@Test func savedChatIdentity() throws {
  let chat = SavedChat(
    provider: .openRouter, model: "org/model",
    exchanges: [
      .init(question: "Hello", answer: "You\nnot a new role", state: .completed),
      .init(question: "More", answer: "Partial", state: .stopped),
    ])
  var shelf = DraftShelf()
  let saved = shelf.saveChat(chat, replacing: nil)
  let id = try #require(saved)
  shelf.toggleFavorite(id: id)
  let updated = shelf.saveChat(chat, replacing: id)
  #expect(updated == id)
  let restored = try DraftShelf(snapshot: shelf.snapshot())
  #expect(restored.entries.count == 1)
  #expect(restored.entries.first?.favorite == true)
  let copy = try #require(restored.entries.first?.conversation)
  #expect(copy.exchanges.count == 2)
  #expect(copy.exchanges.last?.state == .stopped)
  #expect(copy.provider == .openRouter)
  #expect(copy.model == "org/model")
  shelf.remove(id: id)
  let stale = shelf.saveChat(chat, replacing: id)
  #expect(stale == nil)
}

#if canImport(Darwin)
  @Test(.enabled(if: ProcessInfo.processInfo.environment["OMNIAI_PUBLIC_CATALOG"] == "1"))
  func livePublicCatalog() async throws {
    let ids = try await CompatibleTransport.publicOpenRouterCatalog()
    #expect(!ids.isEmpty)
    #expect(ids.allSatisfy(ModelCatalog.valid))
  }
#endif
