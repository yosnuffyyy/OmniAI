import Accelerate
import CryptoKit
import Foundation
import os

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

  func stream(
    _ prompt: String, history: [(String, String)], store: StoryStore,
    emit: @Sendable (String) async throws -> Void
  )
    async throws
  {
    try Task.checkCancellation()
    guard accepts(prompt) else { throw LocalIssue.input }
    switch self {
    case .gguf, .mlx:
      let model = try await store.compact(self)
      try await model.stream(prompt, history: history, emit: emit)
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
    var next = URLRequest(url: url)
    next.setValue(
      task.originalRequest?.value(forHTTPHeaderField: "Range"), forHTTPHeaderField: "Range")
    next.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
    completionHandler(next)
  }
}

/// Public weights only. A single atomic file prevents mixing tokenizer revisions.
actor StoryStore {
  enum State: Equatable {
    case missing, installed, damaged
    case partial(Int)
  }
  private var transferring = false
  private let directory: URL?
  private let transferProtocol: URLProtocol.Type?
  init(directory: URL? = nil, transferProtocol: URLProtocol.Type? = nil) {
    self.directory = directory
    self.transferProtocol = transferProtocol
  }

  static func permitted(_ url: URL) -> Bool {
    url.scheme == "https" && url.port == nil && url.user == nil && url.password == nil
      && ["huggingface.co", "us.aws.cdn.hf.co", "cas-bridge.xethub.hf.co"].contains(url.host ?? "")
  }

  private func location(_ model: LocalModel) throws -> URL {
    guard model != .apple else { throw LocalIssue.invalid }
    let root =
      try directory
      ?? FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      ).appendingPathComponent("OfflineModels", isDirectory: true)
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: true,
      attributes: [.protectionKey: FileProtectionType.complete])
    try VaultFile.protectDirectory(root)
    return root.appendingPathComponent(model.fileName)
  }

  private func verify(_ data: Data, model: LocalModel) throws {
    guard model != .apple, data.count == model.total else { throw LocalIssue.invalid }
    var offset = data.startIndex
    for asset in model.assets {
      try Task.checkCancellation()
      let end = offset + asset.size
      let digest = SHA256.hash(data: data[offset..<end]).map { String(format: "%02x", $0) }.joined()
      guard digest == asset.hash else { throw LocalIssue.invalid }
      offset = end
    }
  }

  private func read(_ model: LocalModel) throws -> Data {
    let data = try ProtectedRecord.read(location(model), maximum: model.total)
    try verify(data, model: model)
    return data
  }

  func load() throws -> StoryModel {
    let data = try read(.story)
    return try StoryModel(
      weights: Data(data.prefix(StoryModel.weightSize)),
      tokenizer: Data(data.suffix(StoryModel.tokenizerSize)))
  }

  func compact(_ model: LocalModel) throws -> CompactLLM {
    guard model.compact else { throw LocalIssue.invalid }
    #if !targetEnvironment(simulator)
      guard os_proc_available_memory() > 950_000_000,
        ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
      else { throw LocalIssue.resources }
    #endif
    let data = try read(model)
    let n = model.assets[0].size
    return try CompactLLM(
      format: model, weights: Data(data.prefix(n)),
      tokenizer: model == .mlx ? Data(data.dropFirst(n)) : nil
    ) { matrix, x in
      let rows = matrix.count / x.count
      var result = [Float](repeating: 0, count: rows)
      vDSP_mmul(matrix, 1, x, 1, &result, 1, vDSP_Length(rows), 1, vDSP_Length(x.count))
      return result
    }
  }

  private func partialSize(_ url: URL) throws -> Int {
    guard FileManager.default.fileExists(atPath: url.path) else { return 0 }
    let keys = try url.resourceValues(forKeys: [
      .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
    ])
    guard keys.isRegularFile == true, keys.isSymbolicLink != true, let size = keys.fileSize else {
      throw LocalIssue.invalid
    }
    return size
  }

  func status(_ model: LocalModel) -> State {
    do {
      let url = try location(model)
      if FileManager.default.fileExists(atPath: url.path) {
        _ = try read(model)
        return .installed
      }
      let n = try partialSize(url.appendingPathExtension("part"))
      guard n <= model.total else { return .damaged }
      return n == 0 ? .missing : .partial(n)
    } catch { return .damaged }
  }

  func remove(_ model: LocalModel = .story) throws {
    guard !transferring else { throw LocalIssue.busy }
    try Task.checkCancellation()
    let file = try location(model)
    for url in [file.appendingPathExtension("part"), file]
    where FileManager.default.fileExists(atPath: url.path) {
      try FileManager.default.removeItem(at: url)
    }
  }

  func install(_ data: Data, model: LocalModel = .story) throws {
    try verify(data, model: model)
    let file = try location(model)
    try Task.checkCancellation()
    try data.write(to: file, options: [.atomic, .completeFileProtection])
    try? FileManager.default.removeItem(at: file.appendingPathExtension("part"))
  }

  func importFiles(_ urls: [URL], model: LocalModel = .story) throws {
    guard !transferring, urls.count == model.assets.count else { throw LocalIssue.invalid }
    var combined = Data()
    for asset in model.assets {
      try Task.checkCancellation()
      guard let url = urls.first(where: { $0.lastPathComponent == asset.name }), url.isFileURL
      else { throw LocalIssue.invalid }
      let access = url.startAccessingSecurityScopedResource()
      defer { if access { url.stopAccessingSecurityScopedResource() } }
      let values = try url.resourceValues(forKeys: [
        .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .isUbiquitousItemKey,
      ])
      guard values.isRegularFile == true, values.isSymbolicLink != true,
        values.isUbiquitousItem != true, values.fileSize == asset.size
      else { throw LocalIssue.invalid }
      combined.append(try ProtectedRecord.read(url, maximum: asset.size))
    }
    try install(combined, model: model)
  }

  func download(
    _ model: LocalModel = .story, allowed: @MainActor @Sendable () -> Bool,
    progress: @MainActor @Sendable (Double) -> Void
  ) async throws {
    guard !transferring, await allowed(), !transferring else { throw LocalIssue.unavailable }
    transferring = true
    defer { transferring = false }
    let file = try location(model)
    let partial = file.appendingPathExtension("part")
    var saved = try partialSize(partial)
    guard saved <= model.total else { throw LocalIssue.invalid }
    if saved == 0 { try Data().write(to: partial, options: [.atomic, .completeFileProtection]) }
    let config = URLSessionConfiguration.ephemeral
    if let transferProtocol { config.protocolClasses = [transferProtocol] }
    config.urlCache = nil
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    config.timeoutIntervalForResource = 900
    let session = URLSession(configuration: config, delegate: StoryRedirects(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    await progress(Double(saved) / Double(model.total))
    var base = 0
    for asset in model.assets {
      defer { base += asset.size }
      let offset = saved - base
      if offset >= asset.size { continue }
      guard offset >= 0, await allowed(), let url = asset.url else { throw LocalIssue.unavailable }
      try Task.checkCancellation()
      var request = URLRequest(url: url)
      request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
      if offset > 0 { request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range") }
      let (stream, response) = try await session.bytes(for: request)
      guard let http = response as? HTTPURLResponse, let endpoint = http.url,
        Self.permitted(endpoint),
        ModelRange.accepts(
          offset: offset, total: asset.size, status: http.statusCode,
          range: http.value(forHTTPHeaderField: "Content-Range"), length: http.expectedContentLength
        )
      else { throw LocalIssue.download }
      let writer = try FileHandle(forWritingTo: partial)
      defer { try? writer.close() }
      guard try writer.seekToEnd() == UInt64(saved) else { throw LocalIssue.invalid }
      var chunk = Data()
      for try await byte in stream {
        guard saved + chunk.count < base + asset.size else { throw LocalIssue.invalid }
        chunk.append(byte)
        if chunk.count == 262144 || saved + chunk.count == base + asset.size {
          try Task.checkCancellation()
          guard await allowed() else { throw LocalIssue.unavailable }
          try writer.write(contentsOf: chunk)
          saved += chunk.count
          chunk.removeAll(keepingCapacity: true)
          await progress(Double(saved) / Double(model.total))
        }
      }
      guard saved == base + asset.size else { throw LocalIssue.download }
    }
    guard await allowed() else { throw LocalIssue.unavailable }
    try Task.checkCancellation()
    do {
      let data = try ProtectedRecord.read(partial, maximum: model.total)
      try install(data, model: model)
    } catch LocalIssue.invalid {
      try? FileManager.default.removeItem(at: partial)
      throw LocalIssue.invalid
    }
  }
}
