import Foundation

struct LocalVoiceGate: Sendable {
  var active: Bool
  var unlocked: Bool
  var model: Bool
  var recognizer: Bool
  var installedVoice: Bool
  var eligible: Bool { active && unlocked && model && recognizer && installedVoice }
}

enum SoundRequest {
  static let model = "eleven_text_to_sound_v2"
  static func body(_ prompt: String, seconds: Int, loop: Bool) throws -> Data {
    let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, text.utf8.count <= 450, (1...30).contains(seconds) else {
      throw MediaError.invalid
    }
    return try JSONSerialization.data(
      withJSONObject: ["model_id": model, "text": text, "duration_seconds": seconds, "loop": loop]
        as [String: Any])
  }
}

struct EditPlan: Sendable, Equatable {
  var start = 0.0
  var end = 1.0
  var gain = 1.0
  var fade = 0.0
  var speed = 1.0
  var muted = false
  var crop = 1.0
  var rotation = 0
  var brightness = 0.0
  var contrast = 1.0
  var saturation = 1.0
  func bounds(duration: Double) throws -> Range<Double> {
    guard duration.isFinite, duration > 0, (0...1).contains(start), (0...1).contains(end),
      end - start >= 0.009, (0...2).contains(gain), (0...0.5).contains(fade),
      (0.5...2).contains(speed)
    else { throw MediaError.invalid }
    return (start * duration)..<(end * duration)
  }
}
