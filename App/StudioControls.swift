import SwiftUI

struct StudioControls: View {
  private var effects = Feedback()
  let studio: Studio
  let prompt: String
  @Environment(Session.self) private var session
  @State private var choice = ""
  @State private var seconds = 2
  @State private var confirm = false
  @State private var key = ""
  @State private var work: Task<Void, Never>?
  @State private var note = ""
  @State private var ai = false
  @State private var loop = false
  @State private var preview: (job: MediaJob, data: Data)?
  @State private var generation = UUID()
  private var option: String { choice.isEmpty ? studio.options[0] : choice }
  private var local: Bool { studio == .effects && !ai }
  private var destination: String {
    ai ? "ElevenLabs" : studio.provider?.rawValue ?? "On this iPhone"
  }
  private var vault: LibraryVault { session.vault }
  private var blocked: String? {
    if !local {
      if !session.canUseCloud {
        return "Cloud access is off. Review Offline Only in Privacy Center."
      }
      if !vault.enabled { return "Enable encrypted Library in Settings before sending a prompt." }
      if prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return "Enter a prompt above."
      }
      if ai && prompt.utf8.count > 450 { return "Shorten the sound description to 450 bytes." }
      if ai && key.isEmpty { return "Enter your ElevenLabs key for this request." }
      if prompt.utf8.count > 4096 { return "Shorten the prompt to 4 KB." }
    }
    if vault.enabled && vault.shelf.entries.count >= DraftShelf.capacity {
      return "Free a Library slot first."
    }
    return nil
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if studio == .effects {
        Picker("Sound engine", selection: $ai) {
          Text("On device").tag(false)
          Text("ElevenLabs AI").tag(true)
        }.pickerStyle(.segmented).disabled(work != nil)
          .onChange(of: ai) { _, _ in
            stop()
            seconds = 2
            note = ""
          }
      }
      Label(destination, systemImage: local ? "iphone" : "cloud")
        .font(.headline)
      Text(ai ? SoundRequest.model : studio.model).font(.footnote.monospaced()).foregroundStyle(
        Ink.detail)
      if ai {
        Stepper("Duration · \(seconds) s", value: $seconds, in: 1...30).disabled(work != nil)
        Toggle("Seamless loop", isOn: $loop).disabled(work != nil)
      } else {
        Picker(
          studio == .speech
            ? "Voice" : local ? "Sound" : studio == .music ? "Style" : "Aspect ratio",
          selection: Binding(get: { option }, set: { choice = $0 })
        ) {
          ForEach(studio.options, id: \.self) { Text($0).tag($0) }
        }.pickerStyle(.menu).disabled(work != nil)
      }
      if local {
        Stepper("Duration · \(seconds) s", value: $seconds, in: 1...8).disabled(work != nil)
        Text(
          "Procedural audio. The draft is an optional title. \(vault.enabled ? "Saved to your encrypted Library." : "Temporary preview only.")"
        ).font(.footnote)
      } else {
        if studio == .video {
          Text("4 seconds · 720p · Silent. Check progress in Library.").font(.footnote)
        }
        if studio == .music { Text("30-second clip").font(.footnote) }
        if studio == .speech { Text("AI-generated voice").font(.footnote) }
        if session.canUseCloud {
          SecureField(
            ai ? "One-use ElevenLabs API key" : "API key or leave blank for saved key", text: $key
          ).privacySensitive()
            .textFieldStyle(.roundedBorder).disabled(work != nil)
        }
      }
      if work != nil {
        HStack {
          ProgressView(local ? "Rendering…" : "Waiting for provider…")
          Button("Stop waiting", role: .cancel) { stop() }
        }
      } else {
        Button(local ? "Render sound" : "Review generation") {
          if local { start() } else { confirm = true }
        }.buttonStyle(PrimaryAction()).disabled(blocked != nil)
        if let blocked { Text(blocked).font(.footnote).foregroundStyle(Ink.detail) }
      }
      if !note.isEmpty { Text(note).font(.callout).accessibilityIdentifier("studioResult") }
      if let preview { MediaPreview(job: preview.job, data: preview.data).id(generation) }
    }.padding().panel()
      .animation(effects.step, value: preview != nil).animation(effects.selection, value: ai)
      .sensoryFeedback(.success, trigger: preview != nil) { _, value in value && effects.haptics }
      .confirmationDialog(
        "Send to \(destination) · \(ai ? SoundRequest.model : studio.model)?",
        isPresented: $confirm,
        titleVisibility: .visible
      ) {
        Button("Generate once · Charges may apply") { start() }
      } message: {
        Text(
          "Your prompt and \(ai ? "\(seconds)s audio" : option) setting go to this provider and its model host. They can read the input and may retain it. Results save to your encrypted Library up to 16 MB. Stopping here may not stop billing."
        )
      }
      .onDisappear { stop() }
      .onChange(of: session.active) { _, active in if !active { stop() } }
      .onChange(of: session.canUseCloud) { _, allowed in if !allowed && !local { stop() } }
  }

  private func stop() {
    if work != nil {
      note =
        local ? "Stopped." : "Stopped waiting. Check Library and provider usage before retrying."
    }
    generation = UUID()
    work?.cancel()
    work = nil
    key = ""
    preview = nil
    confirm = false
  }

  private func start() {
    guard work == nil, blocked == nil, session.active else { return }
    stopPreview()
    let token = generation
    let supplied = key
    key = ""
    let duration = seconds
    let setting = ai ? (loop ? "Loop" : "One shot") : option
    let useAI = ai
    let looping = loop
    let title = local ? "\(setting) · \(duration)s " + String(prompt.prefix(100)) : prompt
    work = Task {
      defer { if token == generation { work = nil } }
      do {
        let bytes: Data
        var job = MediaJob(studio: studio, option: setting, state: .saved)
        if useAI {
          job.aiSeconds = duration
          try await session.authorizeChat()
          try Task.checkCancellation()
          bytes = try await MediaTransport.perform(.sound(title, duration, looping), key: supplied)
        } else if let provider = studio.provider {
          let secret = try await mediaKey(provider, supplied: supplied)
          try await session.authorizeChat()
          try Task.checkCancellation()
          var id: UUID?
          if studio == .video {
            job.state = .unknown
            id = try await vault.record(job, prompt: title)
          }
          guard session.canUseCloud else { throw MediaError.blocked }
          try Task.checkCancellation()
          bytes = try await MediaTransport.perform(.generate(studio, title, setting), key: secret)
          if let id {
            job = try job.checked(bytes)
            _ = try await vault.record(job, prompt: title, id: id)
            if token == generation {
              note = "Video · \(job.state.rawValue). Open Library to check or download."
            }
            return
          }
        } else {
          bytes = try await renderEffect(setting, duration)
        }
        try Task.checkCancellation()
        guard token == generation, session.active else { return }
        if vault.enabled { _ = try await vault.record(job, prompt: title, data: bytes) }
        guard token == generation else { return }
        preview = (job, bytes)
        note = vault.enabled ? "Saved to encrypted Library." : "Sound ready."
      } catch {
        if token == generation { note = mediaMessage(error) }
      }
    }
  }
  private func stopPreview() {
    preview = nil
    generation = UUID()
    note = ""
  }
}

private func renderEffect(_ option: String, _ duration: Int) async throws -> Data {
  try EffectRenderer.render(option, seconds: duration)
}

func mediaKey(_ provider: Provider, supplied: String) async throws -> String {
  if supplied.isEmpty { return try await ProviderKeys().read(provider) }
  try provider.validate(supplied)
  return supplied
}

func mediaMessage(_ error: Error) -> String {
  switch error {
  case ChatIssue.key: "Enter a key or save one in Models."
  case ChatIssue.denied: "Check key, region and model access."
  case ChatIssue.quota: "Check provider quota and spending limits."
  case MediaError.limit: "Output too large. Check provider usage before retrying."
  case MediaError.storage: "Couldn’t save. Check free space and provider usage before retrying."
  default: "Couldn’t finish. Check model access, Library and provider usage before retrying."
  }
}

struct SavedMedia: View {
  let item: Draft
  let job: MediaJob
  let session: Session
  @State private var key = ""
  @State private var bytes: Data?
  @State private var note = ""
  @State private var work: Task<Void, Never>?
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(
        job.edited == true
          ? "Edited copy" : job.aiSeconds.map { "ElevenLabs · \($0) s" } ?? job.studio.model
      ).font(.headline)
      Text(job.option + " · " + job.state.rawValue).foregroundStyle(Ink.detail)
      if job.state == .saved {
        if let bytes {
          MediaPreview(job: job, data: bytes)
        } else {
          Button("Open preview") { run() }.disabled(work != nil)
        }
      } else if job.state == .unknown {
        Text(
          "No job ID received. Check OpenRouter before submitting again to avoid a second charge.")
      } else if [.pending, .generating, .completed].contains(job.state) {
        Text(
          "Uses the OpenRouter job ID. No new generation. Deleting this entry won’t cancel the remote job."
        ).font(.footnote)
        if session.canUseCloud {
          SecureField("OpenRouter key or use saved key", text: $key).privacySensitive()
            .textFieldStyle(.roundedBorder)
          Button(job.state == .completed ? "Download from OpenRouter" : "Check OpenRouter status") {
            run()
          }.disabled(work != nil)
        } else {
          Text("Cloud access is off.")
        }
      }
      if work != nil { ProgressView() }
      if !note.isEmpty { Text(note) }
    }.padding().onDisappear { clear() }
      .onChange(of: session.active) { _, active in if !active { clear() } }
      .onChange(of: session.canUseCloud) { _, allowed in if !allowed { clear() } }
  }
  private func clear() {
    work?.cancel()
    work = nil
    bytes = nil
    key = ""
  }
  private func run() {
    guard work == nil, session.active else { return }
    let supplied = key
    key = ""
    note = ""
    work = Task {
      defer { if !Task.isCancelled { work = nil } }
      do {
        if job.state == .saved {
          let data = try await session.vault.media(item.id)
          try Task.checkCancellation()
          bytes = data
        } else if let remote = job.remote {
          let secret = try await mediaKey(.openRouter, supplied: supplied)
          try await session.authorizeChat()
          try Task.checkCancellation()
          var next = job
          var data: Data?
          if job.state == .completed {
            data = try await MediaTransport.perform(.download(remote), key: secret)
            next.state = .saved
          } else {
            next = try job.checked(await MediaTransport.perform(.poll(remote), key: secret))
          }
          _ = try await session.vault.record(next, prompt: item.text, id: item.id, data: data)
          try Task.checkCancellation()
          bytes = data
          note = "Updated · " + next.state.rawValue
        }
      } catch { if !Task.isCancelled { note = mediaMessage(error) } }
    }
  }
}
