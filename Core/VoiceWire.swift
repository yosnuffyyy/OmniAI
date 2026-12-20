import Foundation

enum VoiceWire {
  static let model = "gemini-live-1"
  static var setup: [String: Any] {
    ["model": "models/" + model, "generationConfig": ["responseModalities": ["AUDIO"]]]
  }
  static func encode(_ object: [String: Any]) throws -> String {
    String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
  }
  static func input(_ data: Data, rate: Int) throws -> String {
    guard (8000...96000).contains(rate), !data.isEmpty, data.count <= 65536,
      data.count.isMultiple(of: 2)
    else { throw MediaError.invalid }
    return try encode([
      "realtimeInput": [
        "audio": ["data": data.base64EncodedString(), "mimeType": "audio/pcm;rate=\(rate)"]
      ]
    ])
  }
  enum Event: Equatable {
    case ready, interrupt, idle
    case audio([Data])
  }
  static func event(_ data: Data) throws -> Event {
    typealias Object = [String: Any]
    guard data.count <= 1024 * 1024,
      let json = try JSONSerialization.jsonObject(with: data) as? Object,
      json["error"] == nil, json["goAway"] == nil
    else { throw MediaError.invalid }
    if json["setupComplete"] is Object { return .ready }
    guard let content = json["serverContent"] as? Object else { return .idle }
    if content["interrupted"] as? Bool == true { return .interrupt }
    guard let turn = content["modelTurn"] as? Object, let parts = turn["parts"] as? [Object] else {
      return .idle
    }
    var chunks: [Data] = []
    for part in parts {
      guard let inline = part["inlineData"] as? Object else { continue }
      guard let mime = inline["mimeType"] as? String,
        ["audio/pcm;rate=24000", "audio/pcm"].contains(mime),
        let text = inline["data"] as? String, let pcm = Data(base64Encoded: text), !pcm.isEmpty,
        pcm.count.isMultiple(of: 2)
      else { throw MediaError.invalid }
      chunks.append(pcm)
    }
    return .audio(chunks)
  }
}
