import AVFoundation
import Speech
import SwiftUI

#if canImport(FoundationModels)
  import FoundationModels
#endif

struct OfflineVoicePanel: View {
  let session: Session
  var body: some View {

    Text("On-device voice").font(.title.bold())
    Text(
      "Speech recognition, Apple’s language model and spoken replies run on this iPhone. No cloud fallback or saved transcript."
    ).foregroundStyle(Ink.detail)
    #if canImport(FoundationModels)
      if #available(iOS 26.0, *) {
        LocalConversation(session: session)
      } else {
        requirement
      }
    #else
      requirement
    #endif
  }
  private var requirement: some View {
    VStack(spacing: 16) {
      VoiceBeacon(symbol: "iphone", listening: false)
      Text(
        "Requires an iOS 26 build and an Apple Intelligence capable iPhone with a downloaded model and speech resources."
      ).font(.callout).padding().panel().accessibilityIdentifier("offlineUnavailable")
    }
  }
}

#if canImport(FoundationModels)
  @available(iOS 26.0, *)
  private struct LocalConversation: View {
    let session: Session
    @State private var voice = DeviceConversation()
    @Environment(\.scenePhase) private var phase
    var body: some View {
      VoiceBeacon(
        symbol: voice.listening ? "waveform" : voice.running ? "sparkles" : "iphone",
        listening: voice.listening)
      Text("Apple Intelligence · English (US)").font(.footnote)
      Text(voice.status).bold().accessibilityIdentifier("localStatus")
      if voice.running {
        if voice.listening {
          Button("Finish turn") { voice.finishTurn() }.buttonStyle(PrimaryAction())
        } else {
          Button("Interrupt and listen") { voice.interrupt(session) }.buttonStyle(PrimaryAction())
        }
        Button("End session", role: .destructive) { voice.stop() }.buttonStyle(.bordered)
      } else if voice.checking {
        ProgressView("Checking permissions…")
      } else if voice.eligible(session) {
        Button("Start offline voice") { voice.start(session) }.buttonStyle(PrimaryAction())
        Text("Allow microphone and speech access when asked. Listening pauses during replies.")
          .font(.footnote)
      } else {
        Text(
          "Check Apple Intelligence, the downloaded model, and US English speech recognition and voice in Settings."
        )
      }
      if !voice.words.isEmpty { Text(verbatim: voice.words).privacySensitive() }
      if !voice.reply.isEmpty { Text(verbatim: voice.reply).privacySensitive() }
      Color.clear.frame(height: 1)
        .onDisappear { voice.stop() }
        .onChange(of: phase) { _, value in
          if value == .background || (value != .active && !voice.checking) { voice.stop() }
        }
        .onChange(of: session.active) { _, active in if !active && !voice.checking { voice.stop() }
        }
        .onChange(of: session.vault.locked) { _, locked in if locked { voice.stop() } }
        .onReceive(
          NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
        ) { _ in voice.stop() }
        .onReceive(
          NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
        ) { note in
          if voice.running,
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
            [
              AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue,
              AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue,
            ].contains(reason)
          {
            voice.stop()
          }
        }
    }
  }

  // Keep recognition callbacks off the main actor until the transcript has been copied.
  private func recognize(
    _ recognizer: SFSpeechRecognizer, request: SFSpeechAudioBufferRecognitionRequest,
    update: @escaping @MainActor @Sendable (String?, Bool, Bool) -> Void
  ) -> SFSpeechRecognitionTask {
    recognizer.recognitionTask(with: request) { result, error in
      let text = result?.bestTranscription.formattedString
      let final = result?.isFinal ?? false
      let failed = error != nil
      Task { @MainActor in update(text, final, failed) }
    }
  }
  private func appendSpeech(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock
  {
    { buffer, _ in request.append(buffer) }
  }

  @available(iOS 26.0, *)
  @MainActor @Observable
  private final class DeviceConversation {
    var words = ""
    var reply = ""
    var status = "Microphone off"
    var listening = false
    var running = false
    var checking = false
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let speaker = AVSpeechSynthesizer()
    private var installed: AVSpeechSynthesisVoice? {
      AVSpeechSynthesisVoice.speechVoices().first {
        $0.language == "en-US" && $0.voiceTraits.isEmpty
      }
    }
    private var model: LanguageModelSession?
    private var engine: AVAudioEngine?
    private var recognition: SFSpeechRecognitionTask?
    private var input: SFSpeechAudioBufferRecognitionRequest?
    private var task: Task<Void, Never>?
    private var silence: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var turn = UUID()
    private weak var owner: Session?
    private var audioActive = false

    func eligible(_ session: Session) -> Bool {
      LocalVoiceGate(
        active: session.active, unlocked: !session.vault.locked,
        model: SystemLanguageModel.default.availability == .available,
        recognizer: recognizer?.supportsOnDeviceRecognition == true
          && recognizer?.isAvailable == true,
        installedVoice: installed != nil
      ).eligible
    }

    func start(_ session: Session) {
      guard !running, !checking, eligible(session) else { return }
      checking = true
      owner = session
      let token = turn
      status = "Checking permissions…"
      task = Task {
        let mic = await AVAudioApplication.requestRecordPermission()
        guard token == turn else { return }
        guard mic else {
          stop("Allow microphone access in Settings.")
          return
        }
        let allowed = await withCheckedContinuation { completion in
          SFSpeechRecognizer.requestAuthorization { result in
            completion.resume(returning: result == .authorized)
          }
        }
        guard token == turn else { return }
        // A system permission prompt can briefly leave the scene inactive.
        for _ in 0..<20 where !session.active && !Task.isCancelled {
          try? await Task.sleep(for: .milliseconds(50))
        }
        guard token == turn, !Task.isCancelled else { return }
        checking = false
        guard allowed, eligible(session) else {
          stop("Check Speech Recognition access and on-device resources.")
          return
        }
        do {
          let device = AVAudioSession.sharedInstance()
          try device.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
          try device.setActive(true)
          audioActive = true
          running = true
          model = LanguageModelSession(
            instructions:
              "Answer in English using at most two short spoken sentences. Avoid markdown.")
          listen(session)
          timeout = Task {
            try? await Task.sleep(for: .seconds(300))
            if !Task.isCancelled { stop("Five-minute session ended.") }
          }
        } catch { stop("Audio unavailable.") }
      }
    }

    private func listen(_ session: Session) {
      guard running, eligible(session), let recognizer else {
        stop()
        return
      }
      turn = UUID()
      let token = turn
      let request = SFSpeechAudioBufferRecognitionRequest()
      request.requiresOnDeviceRecognition = true
      request.shouldReportPartialResults = true
      request.contextualStrings = []
      let audio = AVAudioEngine()
      let node = audio.inputNode
      let format = node.outputFormat(forBus: 0)
      guard format.sampleRate > 0, format.channelCount > 0 else {
        stop("Microphone unavailable.")
        return
      }
      input = request
      engine = audio
      words = ""
      status = "Listening on this iPhone"
      listening = true
      recognition = recognize(recognizer, request: request) { [weak self] text, final, failed in
        guard let self, self.turn == token, self.listening else { return }
        if failed {
          self.stop("On-device recognition ended.")
          return
        }
        if let text, !text.isEmpty { self.words = String(text.prefix(1000)) }
        self.silence?.cancel()
        if final {
          self.finishTurn()
          return
        }
        self.silence = Task {
          try? await Task.sleep(for: .milliseconds(1400))
          if !Task.isCancelled, self.turn == token { self.finishTurn() }
        }
      }
      node.installTap(onBus: 0, bufferSize: 1024, format: nil, block: appendSpeech(request))
      do { try audio.start() } catch { stop("Couldn’t start microphone.") }
    }
    private func releaseMic() {
      listening = false
      silence?.cancel()
      silence = nil
      engine?.stop()
      engine?.inputNode.removeTap(onBus: 0)
      engine = nil
      input?.endAudio()
      input = nil
      recognition?.cancel()
      recognition = nil
    }
    func finishTurn() {
      guard listening, let owner, eligible(owner), let model, let voice = installed else {
        stop()
        return
      }
      releaseMic()
      guard !words.isEmpty else {
        stop("No speech detected.")
        return
      }
      status = "Thinking on device"
      reply = ""
      let token = turn
      let prompt = words
      task = Task {
        do {
          guard prompt.utf8.count <= 2048 else {
            stop("Please use a shorter voice prompt.")
            return
          }
          let lease = try owner.localWork.begin(
            .apple, .voice, ready: owner.canUseLocal && eligible(owner))
          defer { owner.localWork.end(lease) }
          let result = try await model.respond(
            to: prompt, options: GenerationOptions(maximumResponseTokens: 256))
          guard token == turn, !Task.isCancelled else { return }
          guard eligible(owner) else {
            stop()
            return
          }
          reply = String(result.content.prefix(1600))
          let utterance = AVSpeechUtterance(string: reply)
          utterance.voice = voice
          status = "Speaking · Microphone off"
          speaker.speak(utterance)
          repeat { try await Task.sleep(for: .milliseconds(250)) } while speaker.isSpeaking
          try Task.checkCancellation()
          guard token == turn else { return }
          listen(owner)
        } catch { if token == turn { stop("On-device reply unavailable. Start a new session.") } }
      }
    }
    func interrupt(_ session: Session) {
      guard running, !listening else { return }
      turn = UUID()
      task?.cancel()
      if !speaker.isSpeaking {
        model = LanguageModelSession(
          instructions: "Reply in two short spoken sentences in English.")
      }
      speaker.stopSpeaking(at: .immediate)
      listen(session)
    }
    func stop(_ text: String = "Microphone off") {
      turn = UUID()
      running = false
      checking = false
      task?.cancel()
      task = nil
      timeout?.cancel()
      timeout = nil
      releaseMic()
      speaker.stopSpeaking(at: .immediate)
      if audioActive {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      }
      audioActive = false
      model = nil
      words = ""
      reply = ""
      status = text
    }
  }
#endif
