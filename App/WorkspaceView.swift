import SwiftUI

struct WorkspaceView: View {
  let session: Session
  private var shelf: Binding<DraftShelf> {
    Binding(get: { session.vault.shelf }, set: { next in session.vault.change { $0 = next } })
  }
  @State private var drafts: [DraftKind: String] = [:]
  @State private var selected = 0
  @State private var voice = false
  @State private var guide = false
  @State private var libraryID = UUID()

  var effects = Feedback()

  var body: some View {
    TabView(selection: $selected) {
      NavigationStack {
        Group {
          if session.chat.provider != nil {
            ConversationView(session: session).id(session.chat.threadID)
          } else {
            DraftEditor(kind: .chat, text: draft(.chat))
          }
        }
        .navigationTitle("Chat").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarLeading) {
            Button("Live voice", systemImage: "waveform") { voice = true }.labelStyle(.titleAndIcon)
          }
          ToolbarItem(placement: .topBarTrailing) {
            Button {
              guide = true
            } label: {
              Label("Models", systemImage: "cpu").labelStyle(.titleAndIcon)
            }
          }
        }
      }.tabItem { Label("Chat", systemImage: "bubble.left") }.tag(0)
      NavigationStack {
        Studios { kind in
          DraftEditor(kind: kind, text: draft(kind))
            .navigationTitle(kind.rawValue + " Studio").navigationBarTitleDisplayMode(.inline)
        }.navigationTitle("Create")
      }.tabItem { Label("Create", systemImage: "wand.and.stars") }.tag(1)
      NavigationStack {
        DraftEditor(kind: .json, text: draft(.json)).navigationTitle("OmniCode")
          .navigationBarTitleDisplayMode(.inline)
      }.tabItem { Label("OmniCode", systemImage: "chevron.left.forwardslash.chevron.right") }.tag(2)
      NavigationStack {
        DraftLibrary(shelf: shelf, session: session, openChat: { selected = 0 }).navigationTitle(
          "Library")
      }.id(libraryID).tabItem { Label("Library", systemImage: "books.vertical") }.tag(3)
      NavigationStack {
        SettingsView(session: session, count: session.vault.shelf.entries.count, showModels: $guide)
        {
          session.vault.change({ $0 = DraftShelf() }) {
            libraryID = UUID()
            session.chat.clear()
            drafts = [:]
          }
        }.navigationTitle("Settings")
      }.tabItem { Label("Settings", systemImage: "gearshape") }.tag(4)
    }
    .sheet(isPresented: $voice) { VoiceView(session: session) }
    .sheet(isPresented: $guide) { ModelGuide(session: session) }
    .sensoryFeedback(.selection, trigger: selected) { _, _ in effects.haptics }
  }

  private func draft(_ kind: DraftKind) -> Binding<String> {
    Binding(get: { drafts[kind] ?? "" }, set: { drafts[kind] = $0 })
  }
}

extension DraftKind {
  var symbol: String {
    switch self {
    case .chat: "bubble.left"
    case .image: "photo"
    case .video: "film"
    case .speech: "waveform"
    case .effects: "speaker.wave.2"
    case .music: "music.note"
    case .json: "curlybraces"
    }
  }
  var prompt: String {
    switch self {
    case .chat: "What’s on your mind?"
    case .image: "Describe the subject, lighting and framing."
    case .video: "Describe the opening shot, movement and ending."
    case .speech: "Enter the words you want spoken."
    case .effects: "Describe the sound, setting and duration."
    case .music: "Describe the mood, instruments and tempo."
    case .json: "Enter JSON to check it on this device."
    }
  }
}
