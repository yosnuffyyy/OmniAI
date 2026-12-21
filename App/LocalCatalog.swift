import SwiftUI
import UniformTypeIdentifiers

struct LocalCatalog: View {
  let session: Session?
  @State private var choice: LocalModel = .story
  private var size: String {
    switch choice {
    case .story: "1.06 MB"
    case .gguf: "144.81 MB"
    case .mlx: "146.55 MB"
    case .apple: "System"
    }
  }
  private var partial: Int {
    if case .partial(let n) = state { return n }
    return 0
  }
  @State private var state: StoryStore.State?
  @Binding var work: Task<Void, Never>?
  let close: () -> Void
  @State private var message = ""
  @State private var progress: Double?
  @State private var importing = false
  @State private var confirm: Action?
  @State private var appleReady = LocalModel.appleReady
  private var effects = Feedback()

  init(session: Session?, work: Binding<Task<Void, Never>?>, close: @escaping () -> Void) {
    self.session = session
    self._work = work
    self.close = close
  }
  private var allowed: Bool { session?.canUseLocal == true }
  private var busy: Bool {
    work != nil || session?.chat.busy == true || session?.localWork.busy == true
  }
  private enum Action: Identifiable {
    case download, remove
    case select(LocalModel)
    var id: String { title }
    var title: String {
      switch self {
      case .download: "Download model?"
      case .remove: "Remove model files?"
      case .select(let model): "Use \(model.rawValue)?"
      }
    }
  }

  var body: some View {
    Section {
      VStack(alignment: .leading, spacing: 10) {
        Label("On this iPhone", systemImage: "iphone").font(.title3.bold())
        Text("No API key. Prompts stay on your device. One local task runs at a time.").font(
          .subheadline)
        if let session {
          Label(
            session.offline ? "Offline Only" : "Local inference",
            systemImage: "checkmark.shield.fill"
          )
          .font(.caption.bold()).foregroundStyle(.mint)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(18).foregroundStyle(.white)
        .background(
          LinearGradient(
            colors: [
              Color(red: 0.08, green: 0.09, blue: 0.24), Color(red: 0.26, green: 0.2, blue: 0.6),
            ], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 18))
    }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
      .task(id: choice) {
        state = nil
        message = ""
        await refresh()
      }
      .onChange(of: allowed) { _, ok in
        if !ok { work?.cancel() } else { appleReady = LocalModel.appleReady }
      }
      .fileImporter(
        isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true
      ) { result in
        if case .success(let urls) = result { install(urls) }
      }
      .alert(
        confirm?.title ?? "",
        isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
        presenting: confirm
      ) { action in
        switch action {
        case .download: Button("Download") { install(nil) }
        case .remove: Button("Remove", role: .destructive) { remove() }
        case .select(let model): Button("Use in Chat") { select(model) }
        }
        Button("Cancel", role: .cancel) {}
      } message: { action in
        switch action {
        case .download:
          Text(
            "Fetch up to \(size) from Hugging Face and its delivery network. They receive your IP address and model choice. No prompt or API key is sent."
          )
        case .remove:
          Text(
            "This deletes the installed files and clears the active conversation for this model.")
        case .select:
          Text(
            "This disconnects the current model and clears unsaved chat turns. Save the chat to your encrypted Library before switching if you want to resume it."
          )
        }
      }

    Section {
      VStack(alignment: .leading, spacing: 12) {
        Picker("Offline model", selection: $choice) {
          Text("Story").tag(LocalModel.story)
          Text("GGUF").tag(LocalModel.gguf)
          Text("MLX").tag(LocalModel.mlx)
        }.pickerStyle(.segmented).disabled(busy)

        VStack(alignment: .leading, spacing: 8) {
          heading(choice, symbol: choice == .story ? "book.closed.fill" : "cpu.fill")
          Label(
            choice == .story ? "Story completion · \(size)" : "Instruct · 8-bit · \(size)",
            systemImage: "internaldrive"
          )
          .font(.subheadline.bold()).foregroundStyle(Ink.accent)
          Text(
            choice == .story
              ? "Continue a short story offline. For English writing practice only."
              : "Short chats with recent context. Runs on the CPU and needs about 1 GB of free memory. Check important answers."
          )
          .font(.subheadline).foregroundStyle(Ink.detail)
        }.id(choice).transition(.opacity)
        if let session {
          if let progress {
            ProgressView(value: progress).tint(Ink.accent)
            Text(progress.formatted(.percent)).font(.caption.monospacedDigit())
              .contentTransition(.numericText()).animation(
                effects.selection, value: Int(progress * 100))
            Button("Pause download") { work?.cancel() }.buttonStyle(.bordered)
          } else if state == .installed {
            Label("Installed · SHA-256 verified", systemImage: "checkmark.seal.fill")
              .foregroundStyle(Ink.success).font(.subheadline)
            use(choice)
          } else if state != nil {
            if state == .damaged {
              Text("Verification failed. Remove or reinstall this model.").foregroundStyle(
                Ink.danger)
            }
            if partial > 0 {
              ProgressView(value: Double(partial) / Double(choice.total))
              Text("Paused · \(partial / 1024) KiB saved").font(.caption.monospacedDigit())
            }
            Button(
              partial > 0 ? "Resume download" : "Download " + size, systemImage: "arrow.down.circle"
            ) { confirm = .download }
            .buttonStyle(.borderedProminent).disabled(!session.canUseCloud || busy)
            if session.offline {
              Text("Offline Only blocks downloads. Import files from On My iPhone.").font(
                .footnote)
            }
            Button("Import files", systemImage: "folder") { importing = true }
              .buttonStyle(.bordered).disabled(!allowed || busy).accessibilityIdentifier(
                choice == .story ? "importStory" : "importCompact")
            Text("Select " + choice.assets.map(\.name).joined(separator: " and ")).font(
              .footnote.monospaced()
            )
            .foregroundStyle(Ink.detail)
          } else {
            ProgressView()
          }
          if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(Ink.detail) }
          if state == .installed || state == .damaged || partial > 0 {
            Button("Remove model", role: .destructive) { confirm = .remove }.buttonStyle(
              .borderless
            ).disabled(!allowed || busy)
          }
        } else {
          Text("Finish setup to install or import.").font(.footnote)
        }
        Text(
          choice == .story
            ? "karpathy/tinyllamas · MIT · 0bd21da"
            : choice == .gguf
              ? "bartowski · Apache 2.0 · 09816ac" : "mlx-community · Apache 2.0 · 0f0d9b8"
        ).font(.caption.monospaced()).foregroundStyle(
          Ink.detail)
      }.padding(.vertical, 8).animation(effects.step, value: state).animation(
        effects.selection, value: choice
      )
      .sensoryFeedback(.success, trigger: state) { old, next in
        effects.haptics && old != nil && old != .installed && next == .installed
      }
    }.listRowBackground(Ink.surface)

    Section {
      VStack(alignment: .leading, spacing: 12) {
        heading(.apple, symbol: "sparkles")
        Text("Chat · OmniCode edits · Live voice").font(.subheadline.bold())
        Text(
          appleReady
            ? "Ready on this iPhone. Apple manages the model. Voice also requires offline speech support."
            : "Requires iOS 26, supported hardware and Apple Intelligence enabled with the model downloaded. Managed in iPhone Settings."
        ).font(.subheadline).foregroundStyle(Ink.detail)
        if session != nil && appleReady { use(.apple) }
        if session != nil && !appleReady {
          Button("Check availability") { appleReady = LocalModel.appleReady }.buttonStyle(.bordered)
        }
      }.padding(.vertical, 8)
    }.listRowBackground(Ink.surface)
  }

  private func heading(_ model: LocalModel, symbol: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Label(model.rawValue, systemImage: symbol).font(.headline)
      if session?.chat.local == model {
        Label("Active in Chat", systemImage: "checkmark.circle.fill").foregroundStyle(Ink.success)
          .font(.footnote.bold())
      }
    }
  }

  private func use(_ model: LocalModel) -> some View {
    Button("Use in Chat") { confirm = .select(model) }.buttonStyle(.borderedProminent)
      .disabled(!allowed || busy || session?.chat.local == model)
  }

  private func refresh() async {
    guard let session else { return }
    let result = await session.storyStore.status(choice)
    if !Task.isCancelled { state = result }
  }
  private func select(_ model: LocalModel) {
    guard let session, allowed, !busy else { return }
    work = Task {
      defer { work = nil }
      do {
        try await session.chat.selectLocal(model, session: session)
        close()
      } catch { message = LocalIssue.unavailable.rawValue }
    }
  }
  private func install(_ urls: [URL]?) {
    guard let session, allowed, !busy else { return }
    message = ""
    if urls == nil { progress = 0 }
    work = Task {
      defer {
        work = nil
        progress = nil
      }
      do {
        if let urls {
          try await session.storyStore.importFiles(urls, model: choice)
        } else {
          try await session.storyStore.download(
            choice,
            allowed: { session.canUseCloud }, progress: { progress = $0 })
        }
        await refresh()
      } catch {
        if Task.isCancelled {
          Task { await refresh() }
        } else {
          await refresh()
          message =
            (error as? LocalIssue)?.rawValue
            ?? (urls == nil ? LocalIssue.download.rawValue : LocalIssue.invalid.rawValue)
        }
      }
    }
  }
  private func remove() {
    guard let session, allowed, !busy else { return }
    work = Task {
      defer { work = nil }
      do {
        try await session.storyStore.remove(choice)
        if session.chat.local == choice { session.chat.disconnect() }
        message = "Model removed."
        await refresh()
      } catch { message = "Couldn’t remove the model." }
    }
  }
}
