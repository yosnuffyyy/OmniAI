import SwiftUI
import UniformTypeIdentifiers

struct LocalCatalog: View {
  let session: Session?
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
      case .download: "Download TinyStories?"
      case .remove: "Remove TinyStories?"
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
      .task { await refresh() }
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
            "Fetch 1.06 MB from Hugging Face and its delivery network. They receive your IP address and model choice. No prompt or API key is sent."
          )
        case .remove:
          Text("This deletes the installed files and clears the active TinyStories conversation.")
        case .select:
          Text(
            "This disconnects the current model and clears unsaved chat turns. Each prompt runs independently. Local turns are temporary."
          )
        }
      }

    Section {
      VStack(alignment: .leading, spacing: 12) {
        heading(.story, symbol: "book.closed.fill")
        Text("English story completion · 1.06 MB").font(.subheadline.bold())
        Text(
          "Continue a short opening offline. This small model is for writing practice, not questions, code or voice."
        ).font(.subheadline).foregroundStyle(Ink.detail)
        if let session {
          if let progress {
            ProgressView(value: progress).tint(Ink.accent)
            Button("Cancel download") { work?.cancel() }.buttonStyle(.bordered)
          } else if state == .ready {
            Label("Installed · SHA-256 verified", systemImage: "checkmark.seal.fill")
              .foregroundStyle(Ink.success).font(.subheadline)
            use(.story)
          } else if state != nil {
            if state == .damaged {
              Text("Verification failed. Remove or reinstall this model.").foregroundStyle(
                Ink.danger)
            }
            Button("Download 1.06 MB", systemImage: "arrow.down.circle") { confirm = .download }
              .buttonStyle(.borderedProminent).disabled(!session.canUseCloud || busy)
            if session.offline {
              Text("Offline Only blocks downloads. Import both files from On My iPhone.").font(
                .footnote)
            }
            Button("Import files", systemImage: "folder") { importing = true }
              .buttonStyle(.bordered).disabled(!allowed || busy).accessibilityIdentifier(
                "importStory")
            Text("Select stories260K.bin and tok512.bin together.").font(.footnote.monospaced())
              .foregroundStyle(Ink.detail)
          } else {
            ProgressView()
          }
          if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(Ink.detail) }
          if state == .ready || state == .damaged {
            Button("Remove model", role: .destructive) { confirm = .remove }.buttonStyle(
              .borderless
            ).disabled(!allowed || busy)
          }
        } else {
          Text("Finish setup to install or import.").font(.footnote)
        }
        Text("karpathy/tinyllamas · MIT · 0bd21da").font(.caption.monospaced()).foregroundStyle(
          Ink.detail)
      }.padding(.vertical, 8).animation(effects.step, value: state)
        .sensoryFeedback(.success, trigger: state) { old, next in
          effects.haptics && old != nil && old != .ready && next == .ready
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
    let result = await session.storyStore.state()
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
          try await session.storyStore.importFiles(urls)
        } else {
          try await session.storyStore.download(
            allowed: { session.canUseCloud }, progress: { progress = $0 })
        }
        await refresh()
      } catch {
        if !Task.isCancelled {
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
        try await session.storyStore.remove()
        if session.chat.local == .story { session.chat.disconnect() }
        message = "Model removed."
        await refresh()
      } catch { message = "Couldn’t remove the model." }
    }
  }
}
