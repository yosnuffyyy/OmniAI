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
    static func makeSession(timeout: TimeInterval = 60) -> URLSession {
      let config = URLSessionConfiguration.ephemeral
      config.urlCache = nil
      config.httpCookieStorage = nil
      config.urlCredentialStorage = nil
      config.requestCachePolicy = .reloadIgnoringLocalCacheData
      config.timeoutIntervalForRequest = timeout
      config.timeoutIntervalForResource = max(timeout, 240)
      return URLSession(
        configuration: config, delegate: RejectRedirects(), delegateQueue: nil)
    }

    static func catalogRequest(_ provider: Provider, key: String) throws -> URLRequest {
      try provider.validate(key)
      guard let url = URL(string: provider.catalog) else { throw ChatIssue.request }
      var request = URLRequest(url: url)
      switch provider {
      case .gemini: request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
      case .anthropic:
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
      default: request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
      }
      return request
    }

    static func discover(_ provider: Provider, key: String) async throws -> [String] {
      let models = try await fetch(catalogRequest(provider, key: key), provider: provider)
      return models.filter { !$0.contains(key) }
    }

    static func publicOpenRouterCatalog() async throws -> [String] {
      guard let url = URL(string: "https://openrouter.ai/api/v1/models") else {
        throw ChatIssue.request
      }
      return try await fetch(URLRequest(url: url), provider: .openRouter)
    }

    private static func fetch(_ request: URLRequest, provider: Provider) async throws -> [String] {
      let session = makeSession()
      defer { session.invalidateAndCancel() }
      return try await withTaskCancellationHandler {
        try Task.checkCancellation()
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.url == request.url else {
          throw ChatIssue.transport
        }
        try ChatIssue.check(http.statusCode)
        var data = Data()
        for try await byte in bytes {
          guard data.count < 4_194_304 else { throw ChatIssue.catalog }
          data.append(byte)
        }
        return try ModelCatalog.parse(data, provider: provider)
      } onCancel: {
        session.invalidateAndCancel()
      }
    }

    static func request(_ payload: ChatPayload, provider: Provider, key: String) throws
      -> URLRequest
    {
      try provider.validate(key)
      guard provider == payload.destination, ModelCatalog.valid(payload.model),
        let url = URL(string: provider.endpoint)
      else {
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
