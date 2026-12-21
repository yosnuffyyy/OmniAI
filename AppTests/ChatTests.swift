import AVFoundation
import CryptoKit
import Observation
import UIKit
import XCTest

@testable import OmniAI

@MainActor private final class TestPolicy: ChatPolicy {
  var canUseCloud = false
  func authorizeChat() async throws {
    guard canUseCloud else { throw ChatIssue.blocked }
  }
}

private actor SyntheticTransport: ChatTransport {
  private(set) var calls = 0
  private(set) var lastMessages: [String] = []
  func stream(
    _ payload: ChatPayload, provider: Provider, key: String,
    receive: @Sendable (String) async throws -> Void
  ) async throws {
    calls += 1
    lastMessages = payload.messages.map(\.content)
    if key == "synthetic-denied" { throw ChatIssue.denied }
    if payload.messages.last?.content == "replay" {
      for _ in 0..<16 { try await receive("🌱 ") }
    } else if payload.messages.last?.content == "pause" {
      try await receive("Partial")
      try await Task.sleep(for: .seconds(20))
    } else {
      try await receive("Hello ")
      try await receive("world")
    }
  }
}

final class ChatTests: XCTestCase {
  @MainActor func testStreamingObservation() async throws {
    let policy = TestPolicy()
    policy.canUseCloud = true
    let chat = try await syntheticChat(policy)
    XCTAssertTrue(chat.send("example", session: policy))
    // The operation cannot start until the main actor yields.
    let current = try XCTUnwrap(chat.turns.last)
    withObservationTracking {
      _ = chat.turns.count
    } onChange: {
      XCTFail("A chunk or completion invalidated the whole conversation")
    }
    let (events, updates) = AsyncStream<Bool>.makeStream()
    withObservationTracking {
      _ = current.answer.text
    } onChange: {
      updates.yield(true)
    }
    await chat.operation?.value
    XCTAssertEqual(current.answer.text, "Hello world")
    XCTAssertEqual(current.answer.state, .completed)
    updates.finish()
    var iterator = events.makeAsyncIterator()
    let updated = await iterator.next()
    XCTAssertEqual(updated, true, "The active reply must publish changes")
  }

  @MainActor private func syntheticChat(_ policy: TestPolicy) async throws -> LiveChat {
    let chat = LiveChat(
      transport: SyntheticTransport(),
      keys: ProviderKeys(service: "OmniAI.Test." + UUID().uuidString))
    let model = try XCTUnwrap(Provider.deepSeek.models.first)
    chat.connect(
      .deepSeek, model: model, supplied: UUID().uuidString, remember: false, session: policy)
    await chat.operation?.value
    XCTAssertEqual(chat.provider, .deepSeek)
    return chat
  }

  @MainActor func testReleaseWorkloads() async throws {
    let policy = TestPolicy()
    policy.canUseCloud = true
    let chat = try await syntheticChat(policy)
    var shelf = DraftShelf()
    let draft = String(repeating: "a", count: DraftShelf.byteLimit - 6) + "needle"
    for _ in 0..<DraftShelf.capacity { XCTAssertTrue(shelf.add(draft, kind: .chat)) }
    let json = "\"" + String(repeating: "x", count: DraftShelf.byteLimit - 2) + "\""
    let expected = String(repeating: "🌱 ", count: 16)
    func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
    for sample in 1...5 {
      let start = now()
      // Five independent 20-turn transcripts per sample. Never lift production limits.
      for _ in 0..<5 {
        chat.clear()
        for _ in 0..<20 {
          guard chat.send("replay", session: policy) else { return XCTFail("Replay rejected") }
          await chat.operation?.value
          guard let reply = chat.turns.last?.answer, reply.state == .completed,
            reply.text == expected
          else { return XCTFail("Incomplete replay") }
        }
        XCTAssertEqual(chat.turns.count, 20)
        XCTAssertFalse(chat.send("overflow", session: policy))
      }
      let replay = now() - start
      chat.clear()
      XCTAssertTrue(chat.send("pause", session: policy))
      let task = chat.operation
      for _ in 0..<200 where chat.turns.last?.answer.text != "Partial" {
        try await Task.sleep(for: .milliseconds(5))
      }
      XCTAssertEqual(chat.turns.last?.answer.text, "Partial")
      let stopStart = now()
      chat.stop()
      await task?.value
      let stop = now() - stopStart
      XCTAssertEqual(chat.turns.last?.answer.state, .stopped)
      let searchStart = now()
      let results = shelf.matches(
        search: "NEEDLE", kind: nil, favoritesOnly: false, oldestFirst: false)
      let search = now() - searchStart
      XCTAssertEqual(results.count, DraftShelf.capacity)
      let jsonStart = now()
      let formatted = try JSONTool.format(json)
      let format = now() - jsonStart
      XCTAssertEqual(formatted, json)
      print("OMNI_PERF \(sample) \(replay) \(stop) \(search) \(format)")
    }
  }

  @MainActor func testChatLifecycle() async throws {
    let policy = TestPolicy()
    let transport = SyntheticTransport()
    let keys = ProviderKeys(service: "OmniAI.Test." + UUID().uuidString)
    let chat = LiveChat(transport: transport, keys: keys)
    let model = try XCTUnwrap(Provider.deepSeek.models.first)
    let first = UUID().uuidString
    let second = UUID().uuidString
    chat.connect(.deepSeek, model: model, supplied: first, remember: true, session: policy)
    XCTAssertFalse(chat.busy)
    let calls = await transport.calls
    XCTAssertEqual(calls, 0)
    policy.canUseCloud = true

    for value in [first, second] {
      chat.connect(.deepSeek, model: model, supplied: value, remember: true, session: policy)
      await chat.operation?.value
      XCTAssertTrue(chat.provider == .deepSeek, chat.notice ?? "Connection failed")
      let stored = try await keys.read(.deepSeek)
      XCTAssertTrue(stored == value)
    }
    chat.connect(
      .deepSeek, model: model, supplied: "synthetic-denied", remember: true, session: policy)
    await chat.operation?.value
    XCTAssertEqual(chat.notice, ChatIssue.denied.rawValue)
    let preserved = try await keys.read(.deepSeek)
    XCTAssertTrue(preserved == second)
    do {
      _ = try await keys.read(.openAI)
      XCTFail("Credential scope mismatch")
    } catch ChatIssue.key {}
    chat.disconnect()
    chat.connect(.deepSeek, model: model, supplied: nil, remember: false, session: policy)
    await chat.operation?.value
    XCTAssertTrue(chat.send("example", session: policy))
    await chat.operation?.value
    XCTAssertEqual(chat.turns.last?.answer.text, "Hello world")
    XCTAssertTrue(chat.turns.last?.answer.state == .completed)
    XCTAssertTrue(chat.send("pause", session: policy))
    let pending = chat.operation
    for _ in 0..<100 {
      if chat.turns.last?.answer.text == "Partial" { break }
      try await Task.sleep(for: .milliseconds(20))
    }
    chat.stop()
    await pending?.value
    XCTAssertTrue(chat.turns.last?.answer.state == .stopped)
    XCTAssertEqual(chat.turns.last?.answer.text, "Partial")
    let snapshot = try XCTUnwrap(chat.snapshot)
    var shelf = DraftShelf()
    XCTAssertNotNil(shelf.saveChat(snapshot, replacing: nil))
    let file = VaultFile(
      file: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: file.file) }
    let root = SymmetricKey(size: .bits256)
    try file.write(shelf, key: root)
    let recovered = try XCTUnwrap(file.read(key: root).entries.first)
    chat.disconnect()
    XCTAssertFalse(chat.resume(recovered))
    chat.connect(.deepSeek, model: model, supplied: nil, remember: false, session: policy)
    await chat.operation?.value
    let before = await transport.calls
    XCTAssertTrue(chat.resume(recovered))
    let after = await transport.calls
    XCTAssertEqual(before, after)
    XCTAssertEqual(chat.turns.count, 2)
    XCTAssertTrue(chat.turns.last?.answer.state == .stopped)
    XCTAssertTrue(chat.send("continue", session: policy))
    await chat.operation?.value
    let context = await transport.lastMessages
    XCTAssertEqual(context, ["example", "Hello world", "continue"])
    policy.canUseCloud = false
    XCTAssertFalse(chat.send("blocked", session: policy))
    chat.remove(.deepSeek)
    await chat.operation?.value
    XCTAssertTrue(chat.turns.isEmpty)
    do {
      _ = try await keys.read(.deepSeek)
      XCTFail("Key remained after removal")
    } catch ChatIssue.key {}
  }
}

final class CreationTests: XCTestCase {
  @MainActor func testMediaEdits() async throws {
    let bytes = try EffectRenderer.render("Sweep", seconds: 2)
    let audio = MediaJob(studio: .effects, option: "Sweep", state: .saved)
    var edit = EditPlan()
    edit.start = 0.25
    edit.end = 0.75
    edit.fade = 0.1
    let wave = try await MediaRenderer.render(edit, job: audio, data: bytes)
    let player = try AVAudioPlayer(data: wave)
    XCTAssertEqual(player.duration, 1, accuracy: 0.01)
    let peaks = try await MediaRenderer.waveform(wave, "wav")
    XCTAssertTrue(peaks.contains { $0 > 0 })
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 40), format: format)
      .jpegData(withCompressionQuality: 0.9) { context in
        UIColor.red.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 80, height: 40))
      }
    edit.rotation = 1
    edit.crop = 0.5
    let photo = MediaJob(studio: .image, option: "1:1", state: .saved)
    let jpeg = try await MediaRenderer.render(edit, job: photo, data: image)
    let result = try XCTUnwrap(UIImage(data: jpeg))
    XCTAssertEqual(result.size, CGSize(width: 20, height: 40))
  }

  func testMovieEdit() async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".mp4")
    defer { try? FileManager.default.removeItem(at: url) }
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 240,
      ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
      ])
    writer.add(input)
    guard writer.startWriting() else {
      XCTFail("Cannot start fixture encoder: \(String(describing:writer.error))")
      return
    }
    writer.startSession(atSourceTime: .zero)
    var pixel: CVPixelBuffer?
    XCTAssertEqual(
      CVPixelBufferCreate(nil, 320, 240, kCVPixelFormatType_32BGRA, nil, &pixel), kCVReturnSuccess)
    let frame = try XCTUnwrap(pixel)
    CVPixelBufferLockBaseAddress(frame, [])
    memset(try XCTUnwrap(CVPixelBufferGetBaseAddress(frame)), 0, CVPixelBufferGetDataSize(frame))
    CVPixelBufferUnlockBaseAddress(frame, [])
    let deadline = ContinuousClock.now.advanced(by: .seconds(45))
    for i in 0..<12 {
      while !input.isReadyForMoreMediaData {
        guard writer.status == .writing, ContinuousClock.now < deadline else {
          XCTFail("Fixture encoder stalled at frame \(i): \(String(describing:writer.error))")
          writer.cancelWriting()
          return
        }
        try await Task.sleep(for: .milliseconds(20))
      }
      guard adaptor.append(frame, withPresentationTime: CMTime(value: Int64(i), timescale: 6))
      else {
        XCTFail("Cannot encode frame \(i): \(String(describing:writer.error))")
        writer.cancelWriting()
        return
      }
    }
    writer.endSession(atSourceTime: CMTime(value: 2, timescale: 1))
    input.markAsFinished()
    await writer.finishWriting()
    XCTAssertEqual(writer.status, .completed)
    let job = MediaJob(studio: .video, option: "16:9", remote: "job-test", state: .saved)
    var edit = EditPlan()
    edit.end = 0.5
    edit.speed = 2
    let result = try await MediaRenderer.render(edit, job: job, data: Data(contentsOf: url))
    XCTAssertTrue(job.editedCopy.accepts(result))
    let editedURL = url.deletingPathExtension().appendingPathExtension("edit.mp4")
    defer { try? FileManager.default.removeItem(at: editedURL) }
    try result.write(to: editedURL)
    let duration = try await AVURLAsset(url: editedURL).load(.duration)
    XCTAssertEqual(duration.seconds, 0.5, accuracy: 0.1)
  }
}

final class ProjectReaderTests: XCTestCase {
  func testScopedImport() throws {
    let manager = FileManager.default
    let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try manager.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: folder) }
    let file = folder.appendingPathComponent("sample.json")
    try Data("[1,2]".utf8).write(to: file)
    try Data("ignore".utf8).write(to: folder.appendingPathComponent(".hidden.txt"))
    let project = try ProjectReader.read(folder)
    XCTAssertEqual(project.files, ["sample.json": "[1,2]"])
    let staged = try project.stage(.format, "sample.json", value: "")
    XCTAssertTrue(staged.valid)
    XCTAssertEqual(try Data(contentsOf: file), Data("[1,2]".utf8))
    try Data("[]".utf8).write(to: file)
    let updated = try ProjectReader.read(folder)
    XCTAssertThrowsError(try project.checkSource(updated.files))
    let link = folder.appendingPathComponent("alias.json")
    try manager.createSymbolicLink(at: link, withDestinationURL: file)
    XCTAssertThrowsError(try ProjectReader.read(folder))
  }
}

#if OMNI_B
  final class TerminalTests: XCTestCase {
    func testOfflinePython() async throws {
      let plan = try TerminalPlan(
        "python sample.py | wc -w",
        files: ["sample.py": "import omnistats\nprint(omnistats.spread([1, 4, 2]))"])
      let missing = try await WASIFilter.run(plan)
      XCTAssertEqual(missing.1, 1)
      let piped = try await WASIFilter.run(plan, packages: [.omnistats])
      XCTAssertEqual(piped.0, "1\n")
      XCTAssertEqual(piped.1, 0)
      let isolated = try await WASIFilter.run(plan)
      XCTAssertEqual(isolated.1, 1)
      let inline = try await WASIFilter.run(
        TerminalPlan("python3 -c 'print(sum(range(6)))'", files: [:]))
      XCTAssertEqual(inline.0, "15\n")
    }
    func testWASICommands() async throws {
      let files = ["a.txt": "β\nred\nred\nblue"]
      for (line, expected) in [
        ("cat a.txt | wc -l", "3\n"), ("head -n 1 a.txt", "β\n"), ("tail -n 1 a.txt", "blue"),
        ("grep red a.txt | uniq", "red\n"), ("sort a.txt | uniq | wc -w", "3\n"),
        ("wc -c a.txt", "15\n"),
      ] {
        let actual = try await WASIFilter.run(TerminalPlan(line, files: files))
        XCTAssertEqual(actual.0, expected)
        XCTAssertEqual(actual.1, 0)
      }
      let none = try await WASIFilter.run(TerminalPlan("grep missing a.txt", files: files))
      XCTAssertEqual(none.1, 1)
      do {
        let query = "grep " + String(repeating: "a", count: 200) + "b a.txt"
        _ = try await WASIFilter.run(
          TerminalPlan(query, files: ["a.txt": String(repeating: "a", count: 32768)]))
        XCTFail("Instruction cap must stop excessive work")
      } catch TerminalIssue.guest {}
      let clean = try await WASIFilter.run(TerminalPlan("cat b.txt", files: ["b.txt": "fresh"]))
      XCTAssertEqual(clean.0, "fresh")
    }
  }
#endif

#if OMNI_C
  final class LinuxMachineTests: XCTestCase {
    func testEncryptedLinuxReboot() async throws {
      let vm = LinuxMachine()
      let boot = try await vm.boot(nil)
      XCTAssertEqual(boot, "Linux riscv64")
      let listing = try await vm.send(LinuxCommand("ls /"))
      XCTAssertTrue(listing.split(whereSeparator: \.isWhitespace).contains("bin"))
      XCTAssertFalse(listing.contains("[0m"))
      _ = try await vm.send(LinuxCommand("write note privatefixture123"))
      let snapshot = try await vm.shutdown()
      var shelf = DraftShelf()
      shelf.linuxDisk = snapshot
      let file = VaultFile(
        file: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
      defer { try? FileManager.default.removeItem(at: file.file) }
      let key = SymmetricKey(size: .bits256)
      try file.write(shelf, key: key)
      let saved = try file.read(key: key)
      let next = LinuxMachine()
      _ = try await next.boot(try XCTUnwrap(saved.linuxDisk))
      let response = try await next.send(LinuxCommand("cat note"))
      XCTAssertTrue(response.contains("privatefixture123"))
      _ = try await next.shutdown()
      var data = try Data(contentsOf: file.file)
      XCTAssertNil(data.range(of: Data("privatefixture123".utf8)))
      data[data.count - 1] ^= 1
      try data.write(to: file.file)
      XCTAssertThrowsError(try file.read(key: key))
    }
  }
#endif

#if OMNI_MODEL_FIXTURE
  @MainActor final class LocalChatTests: XCTestCase {
    func testOfflineModelLifecycle() async throws {
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString, isDirectory: true)
      defer { try? FileManager.default.removeItem(at: directory) }
      let store = StoryStore(directory: directory)
      let session = Session(storyStore: store)
      session.enter()
      session.active = true
      XCTAssertFalse(session.canUseCloud)
      let bundle = Bundle(for: LocalChatTests.self)
      let weights = try XCTUnwrap(bundle.url(forResource: "stories260K", withExtension: "bin"))
      let tokenizer = try XCTUnwrap(bundle.url(forResource: "tok512", withExtension: "bin"))
      try await store.importFiles([tokenizer, weights])
      try await store.remove()
      let partial = directory.appendingPathComponent(LocalModel.story.fileName + ".part")
      try Data(contentsOf: weights).prefix(524288).write(to: partial)
      let restarted = StoryStore(directory: directory, transferProtocol: ModelFixtureProtocol.self)
      let state = await restarted.status(.story)
      XCTAssertEqual(state, .partial(524288))
      try await restarted.download(.story, allowed: { true }, progress: { _ in })
      XCTAssertFalse(FileManager.default.fileExists(atPath: partial.path))
      var bad = try Data(contentsOf: weights)
      bad[99] ^= 1
      do {
        try await store.install(bad + Data(contentsOf: tokenizer))
        XCTFail("Modified weights must be rejected")
      } catch LocalIssue.invalid {}
      try await session.chat.selectLocal(.story, session: session)
      XCTAssertNil(session.chat.provider)
      XCTAssertFalse(session.chat.sendLocal("🌎", session: session))
      XCTAssertTrue(session.chat.sendLocal("Once upon", session: session))
      await session.chat.operation?.value
      let reply = try XCTUnwrap(session.chat.turns.last)
      XCTAssertEqual(reply.answer.state, .completed)
      XCTAssertTrue(reply.answer.text.hasPrefix(" a time, there was"))
      let history = try XCTUnwrap(session.chat.snapshot)
      var library = DraftShelf()
      XCTAssertNotNil(library.saveChat(history, replacing: nil))
      let encrypted = VaultFile(file: directory.appendingPathComponent("local.sealed"))
      let key = SymmetricKey(size: .bits256)
      try encrypted.write(library, key: key)
      session.chat.disconnect()
      let item = try XCTUnwrap(encrypted.read(key: key).entries.first)
      XCTAssertFalse(session.chat.resume(item))
      try await session.chat.selectLocal(.story, session: session)
      XCTAssertTrue(session.chat.resume(item))
      XCTAssertEqual(session.chat.turns.first?.answer.text, reply.answer.text)
      XCTAssertTrue(session.chat.sendLocal("Once", session: session))
      let late = session.chat.operation
      session.suspend()
      await late?.value
      XCTAssertTrue(session.chat.turns.isEmpty)
      XCTAssertNil(session.chat.local)
      XCTAssertFalse(session.localWork.busy)
      try await store.remove()
      let after = await store.status(.story)
      XCTAssertEqual(after, .missing)
      do {
        try await store.download(allowed: { false }, progress: { _ in XCTFail("Denied download") })
        XCTFail("Offline Only must block downloads")
      } catch LocalIssue.unavailable {}
      XCTAssertFalse(
        StoryStore.permitted(try XCTUnwrap(URL(string: "https://huggingface.co.invalid/model"))))
      XCTAssertFalse(
        StoryStore.permitted(try XCTUnwrap(URL(string: "http://huggingface.co/model"))))
    }
  }
#endif

#if OMNI_MODEL_FIXTURE
  private final class ModelFixtureProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
      do {
        guard let url = request.url,
          let local = Bundle(for: ModelFixtureProtocol.self).url(
            forResource: url.deletingPathExtension().lastPathComponent, withExtension: "bin")
        else { throw LocalIssue.invalid }
        let data = try Data(contentsOf: local)
        let start = url.lastPathComponent == "stories260K.bin" ? 524288 : 0
        guard request.value(forHTTPHeaderField: "Range") == (start > 0 ? "bytes=524288-" : nil),
          data.count > start
        else { throw LocalIssue.invalid }
        var headers = ["Content-Length": String(data.count - start)]
        if start > 0 { headers["Content-Range"] = "bytes \(start)-\(data.count-1)/\(data.count)" }
        guard
          let response = HTTPURLResponse(
            url: url, statusCode: start > 0 ? 206 : 200, httpVersion: nil, headerFields: headers)
        else { throw LocalIssue.invalid }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(data.dropFirst(start)))
        client?.urlProtocolDidFinishLoading(self)
      } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
  }
#endif
