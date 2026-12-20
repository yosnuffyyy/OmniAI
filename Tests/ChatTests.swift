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
