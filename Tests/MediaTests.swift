import Foundation
import Testing

@testable import OmniCore

@Test func studioBoundaries() throws {
  #expect(Studio.image.provider == .gemini)
  #expect(Studio.effects.provider == nil)
  #expect(throws: MediaError.self) { try Studio.video.body(" ", option: "16:9") }
  #expect(throws: MediaError.self) { try Studio.image.body("hello", option: "invalid") }
  for studio in Studio.allCases where studio != .effects {
    let body = try studio.body("hello", option: studio.options[0])
    let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    #expect(json["model"] as? String == studio.model)
    if studio != .video { #expect(json["store"] as? Bool == false) }
  }
  let fake = Data(
    #"{"steps":[{"type":"user_input","content":[{"type":"image","data":"YWJj"}]}],"status":"completed"}"#
      .utf8)
  #expect(throws: MediaError.self) { try Studio.image.extract(fake) }
}

@Test func jobRecovery() throws {
  for unsafe in ["", "../evil", "a/b", "%2f", "abc?token", "https://test", "a\n"] {
    #expect(!MediaJob.safe(unsafe))
  }
  var shelf = DraftShelf()
  let job = MediaJob(studio: .video, option: "16:9", remote: "job-123", state: .pending)
  let created = shelf.record(job, prompt: "sample")
  let id = try #require(created)
  let restored = try DraftShelf(snapshot: shelf.snapshot())
  #expect(restored.entries.first?.media == job)
  #expect(throws: MediaError.self) {
    try job.checked(Data(#"{"id":"other","status":"completed"}"#.utf8))
  }
  let done = try job.checked(
    Data(#"{"id":"job-123","status":"completed","polling_url":"https://example.com"}"#.utf8))
  #expect(done.state == .completed)
  #expect(shelf.record(done, prompt: "sample", id: id) == id)
  shelf.remove(id: id)
  let missing = shelf.record(done, prompt: "sample", id: id)
  #expect(missing == nil)
}

@Test func offlineEffects() throws {
  var outputs = Set<Data>()
  for effect in Studio.effects.options {
    let bytes = try EffectRenderer.render(effect, seconds: 2)
    #expect(bytes.count == 44 + 2 * 24_000 * 2)
    #expect(bytes.starts(with: "RIFF".utf8))
    #expect(bytes.dropFirst(44).contains { $0 != 0 })
    outputs.insert(bytes)
  }
  #expect(outputs.count == Studio.effects.options.count)
  #expect(throws: MediaError.self) { try EffectRenderer.render("Chime", seconds: 0) }
}

@Test func voiceFrames() throws {
  let setup = Data(#"{"setupComplete":{}}"#.utf8)
  #expect(try VoiceWire.event(setup) == .ready)
  let interrupted = Data(#"{"serverContent":{"interrupted":true}}"#.utf8)
  #expect(try VoiceWire.event(interrupted) == .interrupt)
  let response = Data(
    #"{"serverContent":{"modelTurn":{"parts":[{"inlineData":{"mimeType":"audio/pcm;rate=24000","data":"AQI="}}]}}}"#
      .utf8)
  #expect(try VoiceWire.event(response) == .audio([Data([1, 2])]))
  #expect(throws: MediaError.self) { try VoiceWire.input(Data([0]), rate: 16000) }
  #expect(throws: MediaError.self) { try VoiceWire.event(Data(#"{"error":{}}"#.utf8)) }
  let input = try VoiceWire.input(Data([1, 2]), rate: 48000)
  #expect(input.contains("rate=48000"))
}

#if canImport(Darwin)
  @Test func mediaRequests() throws {
    let key = "synthetic-only"
    let request = try MediaTransport.request(.generate(.image, "sun", "1:1"), key: key)
    #expect(request.url?.host == Provider.gemini.host)
    #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == key)
    #expect(request.url?.query == nil)
    for action in [MediaTransport.Action.poll("job-1"), .download("job-1")] {
      let read = try MediaTransport.request(action, key: key)
      #expect(read.httpMethod == "GET")
      #expect(read.httpBody == nil)
      #expect(read.url?.host == Provider.openRouter.host)
      #expect(read.value(forHTTPHeaderField: "Authorization") == "Bearer " + key)
    }
    #expect(throws: MediaError.self) { try MediaTransport.request(.download("a/.."), key: key) }
    #expect(throws: ChatIssue.self) { try MediaTransport.request(.voice, key: "sk-sp-synthetic") }
  }
#endif
