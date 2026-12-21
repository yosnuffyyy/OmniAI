import SwiftUI

@main
struct OmniAIApp: App {
  init() { MediaRenderer.cleanAfterExit() }
  @AppStorage("appearance") private var appearance = Appearance.system
  @Environment(\.scenePhase) private var phase
  @State private var session = Session()

  var body: some Scene {
    WindowGroup {
      RootView(session: session)
        .environment(session.vault)
        .environment(session)
        .onChange(of: phase, initial: true) { _, next in
          session.active = next == .active
          if next == .background { session.suspend() }
        }
        .onChange(of: session.vault.locked) { _, locked in if locked { session.chat.disconnect() } }
        .onReceive(
          NotificationCenter.default.publisher(
            for: UIApplication.protectedDataWillBecomeUnavailableNotification)
        ) { _ in session.suspend() }
        .preferredColorScheme(appearance.scheme)
        .tint(Ink.accent)
        .overlay {
          if phase != .active {
            ZStack {
              Ink.canvas.ignoresSafeArea()
              OrbitMark(size: 72)
            }
          }
        }
    }
  }
}

@MainActor @Observable
final class Session: ChatPolicy {
  enum Stage { case loading, onboarding, workspace, failed }
  let vault = LibraryVault(store: VaultStore())
  private let preference = PrivacyPreference()
  private let gate = RequestGate()
  let chat = LiveChat()
  let storyStore: StoryStore
  init(storyStore: StoryStore = StoryStore()) { self.storyStore = storyStore }
  let localWork = LocalWork()
  var canUseLocal: Bool { active && stage == .workspace && !vault.locked && !saving && !saveFailed }
  private(set) var projectEpoch = UUID()
  var active = false
  var canUseCloud: Bool {
    active && stage == .workspace && !offline && !saving && !vault.locked && !saveFailed
  }

  func suspend() {
    projectEpoch = UUID()
    active = false
    chat.disconnect()
    vault.lock()
  }

  func authorizeChat() async throws {
    guard canUseCloud else { throw ChatIssue.blocked }
    await gate.update(locked: vault.locked, offlineOnly: offline)
    let route = CloudAccess(
      destination: .regularAPI, credentialOrigin: .regularAPI,
      eligibility: .authorized, cost: .userApproved)
    try await gate.dispatch(.cloud(route)) { _ in }
    guard canUseCloud else { throw ChatIssue.blocked }
  }
  private(set) var stage = Stage.loading
  private(set) var offline = true
  private(set) var saving = false
  var saveFailed = false

  func restore() async {
    stage = .loading
    do {
      try await vault.restore()
      let saved = try await preference.read()
      offline = saved ?? true
      await gate.update(locked: true, offlineOnly: offline)
      stage = saved == nil ? .onboarding : .workspace
    } catch {
      stage = .failed
    }
  }

  func persist(_ proposed: Bool) async -> Bool {
    guard !saving else { return false }
    if proposed { chat.disconnect() } else { chat.stop() }
    saving = true
    defer { saving = false }
    do {
      try await preference.save(proposed)
      await gate.update(locked: true, offlineOnly: proposed)
      offline = proposed
      return true
    } catch {
      await gate.update(locked: true, offlineOnly: true)
      offline = true
      chat.disconnect()
      saveFailed = true
      return false
    }
  }

  func enter() { stage = .workspace }
}

struct RootView: View {
  @Bindable var session: Session
  var effects = Feedback()

  var body: some View {
    ZStack {
      Ink.canvas.ignoresSafeArea()
      switch session.stage {
      case .loading:
        ProgressView("Opening OmniAI")
      case .failed:
        ContentUnavailableView {
          Label("Settings unavailable", systemImage: "lock")
        } description: {
          Text("Unlock your iPhone to read your privacy setting.")
        } actions: {
          Button("Retry") { Task { await session.restore() } }
        }
      case .onboarding: GetStartedView(session: session)
      case .workspace:
        if session.vault.locked {
          LockedView()
        } else {
          WorkspaceView(session: session).id(session.vault.epoch)
        }
      }
    }
    .disabled(session.vault.busy)
    .overlay {
      if session.vault.busy { ProgressView().padding().background(Ink.surface, in: Capsule()) }
    }
    .alert(
      "Library",
      isPresented: Binding(
        get: { session.vault.message != nil }, set: { if !$0 { session.vault.message = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(session.vault.message ?? "")
    }
    .animation(effects.reduced ? nil : .easeOut(duration: 0.24), value: session.stage)
    .task { if session.stage == .loading { await session.restore() } }
    .alert("Couldn’t verify your setting", isPresented: $session.saveFailed) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Cloud access remains blocked. Unlock your iPhone and try saving again.")
    }
  }
}
