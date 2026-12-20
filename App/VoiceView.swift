import AVFoundation
import SwiftUI

struct VoiceView: View {
  let session: Session
  @Environment(\.dismiss) private var dismiss
  @State private var voice = LiveVoice()
  private var effects = Feedback()
  @State private var offline = true
  @State private var key = ""
  @State private var consent = false
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 20) {
          Picker("Voice mode", selection: $offline) {
            Text("On device").tag(true)
            Text("Gemini Live").tag(false)
          }.pickerStyle(.segmented)
            .sensoryFeedback(.selection, trigger: offline) { _, _ in effects.haptics }
            .onChange(of: offline) { _, _ in end() }
          if offline {
            OfflineVoicePanel(session: session)
          } else {
            VoiceBeacon(
              symbol: voice.ready && voice.muted ? "mic.slash.fill" : "waveform",
              listening: voice.ready && !voice.muted)
            Text("Gemini Live").font(.largeTitle.bold())
            Text(VoiceWire.model).font(.footnote.monospaced())
            Text(voice.status).font(.headline).accessibilityIdentifier("voiceStatus")
            if voice.running {
              if voice.ready {
                Button(voice.muted ? "Unmute microphone" : "Mute microphone") { voice.toggle() }
                  .buttonStyle(PrimaryAction())
                Button("Interrupt playback") { voice.interrupt() }.buttonStyle(.bordered)
              }
              Button("End session", role: .destructive) { voice.stop() }.buttonStyle(.bordered)
            } else {
              Text(
                "Google receives your microphone audio and may retain it. AI replies play aloud. No transcript is saved in OmniAI. Use headphones for privacy."
              ).foregroundStyle(Ink.detail)
              if session.canUseCloud {
                SecureField("Gemini key or leave blank for saved key", text: $key)
                  .privacySensitive()
                  .textFieldStyle(.roundedBorder)
                Button("Start live voice") { consent = true }.buttonStyle(PrimaryAction())
              } else {
                Text(
                  "Cloud voice is off. Select On device to check local availability."
                ).font(.callout)
              }
            }
          }
        }.padding(24).multilineTextAlignment(.center).animation(effects.selection, value: offline)
      }.background(Ink.canvas).navigationTitle("Live voice").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          Button("Done") {
            end()
            dismiss()
          }
        }
        .confirmationDialog(
          "Stream microphone audio to Google for up to five minutes?", isPresented: $consent,
          titleVisibility: .visible
        ) {
          Button("Connect · Charges may apply") {
            voice.start(session, key: key)
            key = ""
          }
        }
    }.onDisappear { end() }
      .onChange(of: session.canUseCloud) { _, allowed in if !allowed { end() } }
      .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification))
    { _ in end() }
      .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification))
    { note in
      if voice.ready, let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
        reason != AVAudioSession.RouteChangeReason.categoryChange.rawValue
      {
        end()
      }
    }
  }
  private func end() {
    voice.stop()
    key = ""
    consent = false
  }
}

// The tap runs on AVFoundation's audio thread. Copy samples before the buffer expires.
private func microphone(_ sink: AsyncStream<Data>.Continuation) -> AVAudioNodeTapBlock {
  { buffer, _ in
    guard let channel = buffer.floatChannelData?[0], buffer.frameLength <= 32768 else { return }
    var pcm = [Int16]()
    pcm.reserveCapacity(Int(buffer.frameLength))
    for i in 0..<Int(buffer.frameLength) {
      let sample = channel[i * Int(buffer.stride)]
      pcm.append(Int16(min(1, max(-1, sample.isFinite ? sample : 0)) * 32767).littleEndian)
    }
    sink.yield(pcm.withUnsafeBytes { Data($0) })
  }
}

@MainActor @Observable
private final class LiveVoice {
  var status = "Microphone off"
  var ready = false
  var muted = false
  var running: Bool { worker != nil }
  private var worker: Task<Void, Never>?
  private var sender: Task<Void, Never>?
  private var timer: Task<Void, Never>?
  private var transport: URLSession?
  private var socket: URLSessionWebSocketTask?
  private var engine: AVAudioEngine?
  private var player: AVAudioPlayerNode?
  private var output: AVAudioFormat?
  private var tapping = false
  private var playback = UUID()
  private var queued = 0

  func start(_ session: Session, key: String) {
    guard session.canUseCloud, !running else { return }
    status = "Connecting…"
    worker = Task {
      do {
        let secret = try await mediaKey(.gemini, supplied: key)
        try Task.checkCancellation()
        guard await AVAudioApplication.requestRecordPermission() else {
          if !Task.isCancelled { stop("Allow microphone access in Settings.") }
          return
        }
        try Task.checkCancellation()
        try await session.authorizeChat()
        let data = try await MediaTransport.perform(.voice, key: secret)
        try Task.checkCancellation()
        guard session.canUseCloud,
          let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let token = json["name"] as? String, (1...8192).contains(token.utf8.count),
          token.utf8.allSatisfy({ (33...126).contains($0) }),
          let url = URL(
            string:
              "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained"
          )
        else { throw MediaError.invalid }
        var request = URLRequest(url: url)
        request.setValue("Token " + token, forHTTPHeaderField: "Authorization")
        let connection = CompatibleTransport.makeSession(timeout: 320)
        transport = connection
        let channel = connection.webSocketTask(with: request)
        socket = channel
        channel.maximumMessageSize = 1024 * 1024
        channel.resume()
        timeout(20)
        try await channel.send(.string(VoiceWire.encode(["setup": VoiceWire.setup])))
        while !Task.isCancelled {
          let message = try await channel.receive()
          try Task.checkCancellation()
          guard session.canUseCloud else { throw MediaError.blocked }
          let payload: Data
          switch message {
          case .data(let bytes): payload = bytes
          case .string(let text): payload = Data(text.utf8)
          @unknown default: throw MediaError.invalid
          }
          switch try VoiceWire.event(payload) {
          case .ready:
            guard !ready else { throw MediaError.invalid }
            try beginAudio(session)
            timeout(300)
          case .interrupt: interrupt()
          case .audio(let chunks): for chunk in chunks { try play(chunk) }
          case .idle: break
          }
        }
      } catch {
        if !Task.isCancelled {
          stop(
            error is ChatIssue
              ? mediaMessage(error) : "Disconnected. Check microphone, key and Gemini Live access.")
        }
      }
    }
  }

  private func timeout(_ seconds: Int) {
    timer?.cancel()
    timer = Task {
      try? await Task.sleep(for: .seconds(seconds))
      if !Task.isCancelled { stop("Session ended. Microphone off.") }
    }
  }
  private func beginAudio(_ session: Session) throws {
    let device = AVAudioSession.sharedInstance()
    let graph = AVAudioEngine()
    engine = graph
    try device.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker])
    try device.setActive(true)
    try graph.inputNode.setVoiceProcessingEnabled(true)
    let node = AVAudioPlayerNode()
    guard let format = AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1) else {
      throw MediaError.invalid
    }
    output = format
    player = node
    graph.attach(node)
    graph.connect(node, to: graph.mainMixerNode, format: format)
    try graph.start()
    ready = true
    try listen(session)
  }
  private weak var policy: Session?
  private func listen(_ session: Session) throws {
    policy = session
    guard session.canUseCloud, let engine, let socket, !tapping else { throw MediaError.blocked }
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.channelCount > 0, format.commonFormat == .pcmFormatFloat32,
      (8000...96000).contains(format.sampleRate)
    else { throw MediaError.invalid }
    let rate = Int(format.sampleRate)
    let (stream, sink) = AsyncStream<Data>.makeStream(bufferingPolicy: .bufferingNewest(3))
    input.installTap(onBus: 0, bufferSize: 1024, format: nil, block: microphone(sink))
    tapping = true
    muted = false
    status = "Microphone live · Google"
    sender = Task {
      do {
        for await chunk in stream {
          guard !Task.isCancelled, session.canUseCloud, !muted else { return }
          try await socket.send(.string(VoiceWire.input(chunk, rate: rate)))
        }
      } catch { if !Task.isCancelled { stop("Audio connection ended.") } }
    }
  }

  func toggle() {
    guard ready, let policy else { return }
    if muted {
      do { try listen(policy) } catch { stop() }
    } else {
      mute()
      status = "Microphone muted"
    }
  }
  private func mute() {
    muted = true
    sender?.cancel()
    sender = nil
    if tapping {
      engine?.inputNode.removeTap(onBus: 0)
      tapping = false
    }
  }
  func interrupt() {
    playback = UUID()
    queued = 0
    player?.stop()
  }
  private func play(_ bytes: Data) throws {
    let count = bytes.count / 2
    guard ready, let player, let output, queued + count <= 24000 * 30,
      let buffer = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: AVAudioFrameCount(count)),
      let channel = buffer.floatChannelData?[0]
    else { throw MediaError.invalid }
    buffer.frameLength = buffer.frameCapacity
    for i in 0..<count {
      channel[i] =
        Float(Int16(bitPattern: UInt16(bytes[2 * i]) | UInt16(bytes[2 * i + 1]) << 8)) / 32768
    }
    queued += count
    let token = playback
    player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
      Task { @MainActor in if let self, self.playback == token { self.queued -= count } }
    }
    if !player.isPlaying { player.play() }
  }
  func stop(_ message: String = "Microphone off") {
    worker?.cancel()
    worker = nil
    timer?.cancel()
    timer = nil
    mute()
    interrupt()
    ready = false
    engine?.stop()
    if engine != nil {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    engine = nil
    player = nil
    output = nil
    socket?.cancel(with: .normalClosure, reason: nil)
    socket = nil
    transport?.invalidateAndCancel()
    transport = nil
    status = message
  }
}
