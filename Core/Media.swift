import Foundation

enum MediaError: Error { case invalid, limit, storage, blocked }

enum Studio: String, Codable, CaseIterable, Sendable {
  case image = "Image"
  case video = "Video"
  case speech = "Speech"
  case music = "Music"
  case effects = "Sound Effects"
  var provider: Provider? {
    switch self {
    case .video: .openRouter
    case .effects: nil
    default: .gemini
    }
  }
  var model: String {
    switch self {
    case .image: "gemini-nano-banana-3"
    case .video: "bytedance/seedance-2.0"
    case .speech: "gemini-3.8-flash-tts"
    case .music: "lyria-3-clip-preview"
    case .effects: "Local synthesizer"
    }
  }
  var options: [String] {
    switch self {
    case .image: ["1:1", "16:9", "9:16"]
    case .video: ["16:9", "9:16"]
    case .speech: ["Kore", "Puck", "Aoede"]
    case .music: ["Freeform", "Instrumental", "With vocals"]
    case .effects: ["Chime", "Sweep", "Pulse", "Wind"]
    }
  }
  var fileType: String {
    switch self {
    case .image: "jpg"
    case .video: "mp4"
    case .speech, .effects: "wav"
    case .music: "mp3"
    }
  }
  func body(_ text: String, option: String) throws -> Data {
    guard options.contains(option), text.utf8.count <= 4096,
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { throw MediaError.invalid }
    var body: [String: Any] = ["model": model, "input": text, "store": false]
    switch self {
    case .image:
      body["response_format"] = [
        "type": "image", "mime_type": "image/jpeg", "aspect_ratio": option, "image_size": "1K",
      ]
    case .video:
      body = [
        "model": model, "prompt": text, "duration": 4, "resolution": "720p",
        "generate_audio": false, "aspect_ratio": option,
      ]
    case .speech:
      body["response_format"] = ["type": "audio"]
      body["generation_config"] = ["speech_config": [["voice": option]]]
    case .music:
      if option != "Freeform" { body["input"] = option + ". " + text }
    case .effects: throw MediaError.invalid
    }
    return try JSONSerialization.data(withJSONObject: body)
  }

  static let limit = 16 * 1024 * 1024
  func accepts(_ data: Data) -> Bool {
    guard data.count >= 12, data.count <= Self.limit else { return false }
    switch self {
    case .image: return data.starts(with: [255, 216, 255])
    case .music:
      return data.starts(with: "ID3".utf8)
        || (data.first == 255 && data[data.startIndex + 1] & 224 == 224)
    case .speech, .effects:
      return data.starts(with: "RIFF".utf8) && data.dropFirst(8).starts(with: "WAVE".utf8)
    case .video: return data.dropFirst(4).starts(with: "ftyp".utf8)
    }
  }
  func extract(_ response: Data) throws -> Data {
    typealias Object = [String: Any]
    guard provider == .gemini,
      let json = try JSONSerialization.jsonObject(with: response) as? Object,
      json["status"] as? String == "completed", let steps = json["steps"] as? [Object]
    else { throw MediaError.invalid }
    for step in steps.reversed() where step["type"] as? String == "model_output" {
      for part in (step["content"] as? [Object] ?? []).reversed() {
        guard part["type"] as? String == (self == .image ? "image" : "audio"),
          let encoded = part["data"] as? String, let bytes = Data(base64Encoded: encoded)
        else { continue }
        guard bytes.count <= Self.limit else { throw MediaError.limit }
        guard accepts(bytes) else { throw MediaError.invalid }
        return bytes
      }
    }
    throw MediaError.invalid
  }
}

struct MediaJob: Codable, Equatable, Sendable {
  enum State: String, Codable, Sendable {
    case unknown, pending
    case generating = "in_progress"
    case completed, cancelled, failed, expired, saved
  }
  let studio: Studio
  let option: String
  var remote: String?
  var state: State
  var aiSeconds: Int?
  var edited: Bool?
  var editedCopy: Self {
    var copy = self
    copy.remote = nil
    copy.edited = true
    return copy
  }
  var fileType: String {
    if edited == true && studio == .music { return "wav" }
    if aiSeconds != nil && edited != true { return "mp3" }
    return studio.fileType
  }
  func accepts(_ data: Data) -> Bool {
    if fileType == "mp3" { return Studio.music.accepts(data) }
    if fileType == "wav" { return Studio.speech.accepts(data) }
    return studio.accepts(data)
  }
  static func safe(_ value: String) -> Bool {
    (1...180).contains(value.utf8.count)
      && value.utf8.allSatisfy {
        (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
          || $0 == 95
      }
  }
  var valid: Bool {
    if let aiSeconds {
      return studio == .effects && (1...30).contains(aiSeconds)
        && ["Loop", "One shot"].contains(option) && remote == nil && state == .saved
    }
    guard studio.options.contains(option) else { return false }
    if edited == true || studio != .video { return remote == nil && state == .saved }
    if let remote { return Self.safe(remote) && state != .unknown }
    return state == .unknown
  }
  func checked(_ data: Data) throws -> Self {
    guard studio == .video,
      let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let id = json["id"] as? String, Self.safe(id), remote == nil || remote == id,
      let raw = json["status"] as? String, let next = State(rawValue: raw), next != .unknown,
      next != .saved
    else { throw MediaError.invalid }
    return Self(studio: studio, option: option, remote: id, state: next)
  }
}
