import Foundation
import Testing

@testable import OmniCore

@Test func effectRequestPolicy() throws {
  let body = try SoundRequest.body(" rain ", seconds: 3, loop: true)
  let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
  #expect(json["duration_seconds"] as? Int == 3)
  #expect(json["loop"] as? Bool == true)
  #expect(json["model_id"] as? String == SoundRequest.model)
  #expect(throws: MediaError.self) { try SoundRequest.body(" ", seconds: 4, loop: false) }
  #expect(throws: MediaError.self) { try SoundRequest.body("waves", seconds: 31, loop: false) }
  #if canImport(Darwin)
    let req = try MediaTransport.request(.sound("rain", 3, false), key: "synthetic-example")
    #expect(req.url?.host == "api.elevenlabs.io")
    #expect(req.value(forHTTPHeaderField: "xi-api-key") == "synthetic-example")
    #expect(req.value(forHTTPHeaderField: "Authorization") == nil)
    #expect(req.url?.query == nil)
  #endif
}

@Test func editBoundaries() throws {
  var edit = EditPlan()
  edit.start = 0.2
  edit.end = 0.7
  let range = try edit.bounds(duration: 10)
  #expect(range.lowerBound == 2)
  #expect(range.upperBound == 7)
  edit.end = 0.1
  #expect(throws: MediaError.self) { try edit.bounds(duration: 10) }
  #expect(throws: MediaError.self) { try edit.bounds(duration: .infinity) }
  let job = MediaJob(studio: .effects, option: "Loop", state: .saved, aiSeconds: 4)
  var shelf = DraftShelf()
  let original = shelf.record(job, prompt: "Train")
  let copy = shelf.record(job.editedCopy, prompt: "Edit")
  #expect(copy != nil && original != nil && copy != original)
  let restored = try DraftShelf(snapshot: shelf.snapshot())
  #expect(restored.entries.first?.media?.fileType == "wav")
  #expect(restored.entries.last?.media?.fileType == "mp3")
  #expect(!MediaJob(studio: .video, option: "16:9", state: .pending, edited: true).valid)
}

@Test func offlineVoiceGate() {
  let all = LocalVoiceGate(
    active: true, unlocked: true, model: true, recognizer: true, installedVoice: true)
  #expect(all.eligible)
  for field in [\LocalVoiceGate.active, \.unlocked, \.model, \.recognizer, \.installedVoice] {
    var missing = all
    missing[keyPath: field] = false
    #expect(!missing.eligible)
  }
}
