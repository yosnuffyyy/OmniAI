import CryptoKit
import Foundation

#if canImport(FoundationModels)
  import FoundationModels
#endif

extension LocalModel {
  static var appleReady: Bool {
    #if canImport(FoundationModels)
      if #available(iOS 26.0, *) { return SystemLanguageModel.default.availability == .available }
    #endif
    return false
  }

  func stream(_ prompt: String, store: StoryStore, emit: @Sendable (String) async throws -> Void)
    async throws
  {
    try Task.checkCancellation()
    guard accepts(prompt) else { throw LocalIssue.input }
    switch self {
    case .story:
      let model = try await store.load()
      let text = try await model.generate(prompt, limit: 64, emit: emit)
      guard !text.isEmpty else { throw LocalIssue.failed }
    case .apple:
      #if canImport(FoundationModels)
        if #available(iOS 26.0, *), Self.appleReady {
          let model = LanguageModelSession(
            instructions: "Respond concisely to the current message.")
          let stream = model.streamResponse(
            to: prompt, options: GenerationOptions(maximumResponseTokens: 512))
          var previous = ""
          for try await part in stream {
            try Task.checkCancellation()
            let next = part.content
            guard next.utf8.starts(with: previous.utf8) else { throw LocalIssue.failed }
            let suffix = String(decoding: next.utf8.dropFirst(previous.utf8.count), as: UTF8.self)
            if !suffix.isEmpty { try await emit(suffix) }
            previous = next
          }
          guard !previous.isEmpty else { throw LocalIssue.failed }
          return
        }
      #endif
      throw LocalIssue.unavailable
    }
  }
}

private final class StoryRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    guard response.url?.host == "huggingface.co", let url = request.url, StoryStore.permitted(url),
      request.httpMethod == "GET"
    else {
      completionHandler(nil)
      return
    }
    completionHandler(URLRequest(url: url))
  }
}

/// Public weights only. A single atomic file prevents mixing tokenizer revisions.
actor StoryStore {
  enum State: Equatable { case missing, ready, damaged }
  static let revision = "0bd21da7698eaf29a0d7de3992de8a46ef624add"
  static let weights = "stories260K.bin"
  static let tokenizer = "tok512.bin"
  private let directory: URL?
  init(directory: URL? = nil) { self.directory = directory }
  private static let size = StoryModel.weightSize + StoryModel.tokenizerSize

  static func permitted(_ url: URL) -> Bool {
    url.scheme == "https" && url.port == nil && url.user == nil && url.password == nil
      && ["huggingface.co", "us.aws.cdn.hf.co", "cas-bridge.xethub.hf.co"].contains(url.host ?? "")
  }

  private func location() throws -> URL {
    let root =
      try directory
      ?? FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      ).appendingPathComponent("OfflineModels", isDirectory: true)
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: true,
      attributes: [.protectionKey: FileProtectionType.complete])
    try VaultFile.protectDirectory(root)
    return root.appendingPathComponent("story-v1.model")
  }

  private func verify(_ bytes: Data) throws -> StoryModel {
    guard bytes.count == Self.size else { throw LocalIssue.invalid }
    let weights = Data(bytes.prefix(StoryModel.weightSize))
    let tokenizer = Data(bytes.suffix(StoryModel.tokenizerSize))
    func digest(_ data: Data) -> String {
      SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    guard digest(weights) == "b0a507e7ad0f626624f17112325e66691f9076d622e1d3274d103d00299f2696",
      digest(tokenizer) == "037cb335abb25d1fa9e8ecae30ed2a3a8ace9302862ebcdc05d51a6bbb10c312"
    else { throw LocalIssue.invalid }
    return try StoryModel(weights: weights, tokenizer: tokenizer)
  }

  func load() throws -> StoryModel {
    try Task.checkCancellation()
    return try verify(ProtectedRecord.read(location(), maximum: Self.size))
  }
  func state() -> State {
    do {
      guard FileManager.default.fileExists(atPath: try location().path) else { return .missing }
      _ = try load()
      return .ready
    } catch { return .damaged }
  }
  func remove() throws {
    try Task.checkCancellation()
    try FileManager.default.removeItem(at: location())
  }
  func install(_ bytes: Data) throws {
    try Task.checkCancellation()
    _ = try verify(bytes)
    let url = try location()
    try Task.checkCancellation()
    try bytes.write(to: url, options: [.atomic, .completeFileProtection])
  }
  func importFiles(_ urls: [URL]) throws {
    guard urls.count == 2, let w = urls.first(where: { $0.lastPathComponent == Self.weights }),
      let t = urls.first(where: { $0.lastPathComponent == Self.tokenizer })
    else { throw LocalIssue.invalid }
    func read(_ url: URL, size: Int) throws -> Data {
      let access = url.startAccessingSecurityScopedResource()
      defer { if access { url.stopAccessingSecurityScopedResource() } }
      let values = try url.resourceValues(forKeys: [
        .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .isUbiquitousItemKey,
      ])
      guard url.isFileURL, values.isRegularFile == true, values.isSymbolicLink != true,
        values.isUbiquitousItem != true, values.fileSize == size
      else { throw LocalIssue.invalid }
      return try ProtectedRecord.read(url, maximum: size)
    }
    try install(read(w, size: StoryModel.weightSize) + read(t, size: StoryModel.tokenizerSize))
  }

  func download(
    allowed: @MainActor @Sendable () -> Bool, progress: @MainActor @Sendable (Double) -> Void
  ) async throws {
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    config.timeoutIntervalForResource = 90
    let session = URLSession(configuration: config, delegate: StoryRedirects(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    var result = Data()
    for (name, count) in [
      (Self.weights, StoryModel.weightSize), (Self.tokenizer, StoryModel.tokenizerSize),
    ] {
      try Task.checkCancellation()
      guard await allowed(),
        let url = URL(
          string:
            "https://huggingface.co/karpathy/tinyllamas/resolve/\(Self.revision)/stories260K/\(name)"
        )
      else { throw LocalIssue.unavailable }
      let (stream, response) = try await session.bytes(for: URLRequest(url: url))
      guard let http = response as? HTTPURLResponse, http.statusCode == 200,
        let endpoint = http.url, Self.permitted(endpoint),
        http.expectedContentLength == -1 || http.expectedContentLength == Int64(count)
      else { throw LocalIssue.download }
      let target = result.count + count
      for try await byte in stream {
        guard result.count < target else { throw LocalIssue.invalid }
        result.append(byte)
        if result.count.isMultiple(of: 32768) {
          try Task.checkCancellation()
          guard await allowed() else { throw LocalIssue.unavailable }
          await progress(Double(result.count) / Double(Self.size))
        }
      }
      guard result.count == target else { throw LocalIssue.download }
    }
    guard await allowed() else { throw LocalIssue.unavailable }
    try install(result)
  }
}
