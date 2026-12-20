#if canImport(Darwin)
  import Foundation

  enum MediaTransport {
    enum Action {
      case generate(Studio, String, String)
      case poll(String)
      case download(String)
      case sound(String, Int, Bool)
      case voice
    }

    static func request(_ action: Action, key: String) throws -> URLRequest {
      let provider: Provider
      var path: String
      var body: Data?
      switch action {
      case .generate(let studio, let text, let option):
        guard let target = studio.provider else { throw MediaError.invalid }
        provider = target
        path = studio == .video ? "/api/v1/videos" : "/v1beta/interactions"
        body = try studio.body(text, option: option)
      case .poll(let id), .download(let id):
        guard MediaJob.safe(id) else { throw MediaError.invalid }
        provider = .openRouter
        path = "/api/v1/videos/" + id
        if case .download = action { path += "/content?index=0" }
      case .sound(let prompt, let seconds, let loop):
        guard (8...512).contains(key.utf8.count), key.utf8.allSatisfy({ (33...126).contains($0) }),
          !key.lowercased().hasPrefix("sk-sp-"),
          let url = URL(string: "https://api.elevenlabs.io/v1/sound-generation")
        else { throw ChatIssue.key }
        var request = URLRequest(url: url, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try SoundRequest.body(prompt, seconds: seconds, loop: loop)
        return request
      case .voice:
        provider = .gemini
        path = "/v1beta/auth_tokens"
        body = try JSONSerialization.data(
          withJSONObject: [
            "uses": 1,
            "expireTime": ISO8601DateFormatter().string(from: Date().addingTimeInterval(360)),
            "bidiGenerateContentSetup": VoiceWire.setup,
          ] as [String: Any])
      }
      try provider.validate(key)
      guard let url = URL(string: "https://" + provider.host + path) else {
        throw MediaError.invalid
      }
      var request = URLRequest(url: url, timeoutInterval: 300)
      if provider == .gemini {
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        if path == "/v1beta/interactions" {
          request.setValue("2026-05-20", forHTTPHeaderField: "Api-Revision")
        }
      } else {
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
      }
      if let body {
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
      }
      return request
    }

    static func perform(_ action: Action, key: String) async throws -> Data {
      let request = try request(action, key: key)
      let maximum: Int
      switch action {
      case .sound: maximum = 2 * 1024 * 1024
      case .download: maximum = Studio.limit
      case .generate(let studio, _, _) where studio != .video: maximum = 24 * 1024 * 1024
      default: maximum = 128 * 1024
      }
      let session = CompatibleTransport.makeSession(timeout: 300)
      defer { session.invalidateAndCancel() }
      try Task.checkCancellation()
      let (stream, response) = try await session.bytes(for: request)
      guard let http = response as? HTTPURLResponse, http.url == request.url else {
        throw MediaError.invalid
      }
      if http.statusCode != 202 && http.statusCode != 201 { try ChatIssue.check(http.statusCode) }
      if case .download = action {
        guard ["video/mp4", "application/octet-stream"].contains(http.mimeType ?? "") else {
          throw MediaError.invalid
        }
      } else if case .sound = action {
        guard http.statusCode == 200, ["audio/mpeg", "audio/mp3"].contains(http.mimeType ?? "")
        else { throw MediaError.invalid }
      } else if http.mimeType != "application/json" {
        throw MediaError.invalid
      }
      guard http.expectedContentLength <= Int64(maximum) else { throw MediaError.limit }
      var data = Data()
      for try await byte in stream {
        if data.count % 16384 == 0 { try Task.checkCancellation() }
        guard data.count < maximum else { throw MediaError.limit }
        data.append(byte)
      }
      try Task.checkCancellation()
      if case .generate(let studio, _, _) = action, studio != .video {
        return try studio.extract(data)
      }
      if case .sound = action, !Studio.music.accepts(data) { throw MediaError.invalid }
      return data
    }
  }
#endif
