#if canImport(Darwin)
  import Foundation

  protocol ChatTransport: Sendable {
    func stream(
      _ payload: ChatPayload, provider: Provider, key: String,
      receive: @Sendable (String) async throws -> Void) async throws
  }

  private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
      _ session: URLSession, task: URLSessionTask,
      willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
      completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
      completionHandler(nil)
    }
  }

  struct CompatibleTransport: ChatTransport {
    static func request(_ payload: ChatPayload, provider: Provider, key: String) throws
      -> URLRequest
    {
      try provider.validate(key)
      guard provider.models.contains(payload.model), let url = URL(string: provider.endpoint) else {
        throw ChatIssue.request
      }
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
      request.httpBody = try JSONEncoder().encode(payload)
      return request
    }

    func stream(
      _ payload: ChatPayload, provider: Provider, key: String,
      receive: @Sendable (String) async throws -> Void
    ) async throws {
      let request = try Self.request(payload, provider: provider, key: key)
      let config = URLSessionConfiguration.ephemeral
      config.urlCache = nil
      config.httpCookieStorage = nil
      config.urlCredentialStorage = nil
      config.requestCachePolicy = .reloadIgnoringLocalCacheData
      config.timeoutIntervalForRequest = 60
      config.timeoutIntervalForResource = 240
      let session = URLSession(
        configuration: config, delegate: RejectRedirects(), delegateQueue: nil)
      defer { session.invalidateAndCancel() }
      try await withTaskCancellationHandler {
        try Task.checkCancellation()
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.url == request.url else {
          throw ChatIssue.transport
        }
        try ChatIssue.check(http.statusCode)
        guard http.mimeType == "text/event-stream" else { throw ChatIssue.stream }
        var parser = ChatEvents()
        var pending = ""
        var last = ContinuousClock.now
        var first = true
        for try await byte in bytes {
          try Task.checkCancellation()
          if let text = try parser.feed(byte) {
            pending += text
            if first || last.duration(to: .now) >= .milliseconds(50) || pending.utf8.count >= 512 {
              try await receive(pending)
              pending = ""
              first = false
              last = .now
            }
          }
          if parser.done { break }
        }
        if !pending.isEmpty { try await receive(pending) }
        guard parser.done else { throw ChatIssue.stream }
      } onCancel: {
        session.invalidateAndCancel()
      }
    }
  }
#endif
