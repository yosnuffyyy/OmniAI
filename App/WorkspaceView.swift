import SwiftUI

struct WorkspaceView: View {
  let session: Session
  @State private var shelf = DraftShelf()
  @State private var drafts: [DraftKind: String] = [:]
  @State private var selected = 0
  @State private var guide = false
  @State private var libraryID = UUID()

  var body: some View {
    TabView(selection: $selected) {
      NavigationStack {
        DraftEditor(kind: .chat, text: draft(.chat), shelf: $shelf)
          .navigationTitle("Chat")
          .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
              Button("Models", systemImage: "cpu") { guide = true }
            }
          }
      }.tabItem { Label("Chat", systemImage: "bubble.left") }.tag(0)
      NavigationStack {
        List {
          Section {
            ForEach(DraftKind.allCases.filter { $0 != .chat && $0 != .json }, id: \.self) { kind in
              NavigationLink {
                DraftEditor(kind: kind, text: draft(kind), shelf: $shelf)
                  .navigationTitle(kind.rawValue + " Studio").navigationBarTitleDisplayMode(.inline)
              } label: {
                Label(kind.rawValue, systemImage: kind.symbol).padding(.vertical, 10)
              }
            }
          } footer: {
            Text("Prepare prompts locally. Generation needs a compatible model.")
          }
        }.navigationTitle("Create")
      }.tabItem { Label("Create", systemImage: "wand.and.stars") }.tag(1)
      NavigationStack {
        DraftEditor(kind: .json, text: draft(.json), shelf: $shelf).navigationTitle("OmniCode")
      }.tabItem { Label("OmniCode", systemImage: "chevron.left.forwardslash.chevron.right") }.tag(2)
      NavigationStack {
        DraftLibrary(shelf: $shelf).navigationTitle("Library")
      }.id(libraryID).tabItem { Label("Library", systemImage: "books.vertical") }.tag(3)
      NavigationStack {
        SettingsView(session: session, count: shelf.entries.count, showModels: $guide) {
          libraryID = UUID()
          drafts = [:]
          shelf = DraftShelf()
        }.navigationTitle("Settings")
      }.tabItem { Label("Settings", systemImage: "gearshape") }.tag(4)
    }
    .sheet(isPresented: $guide) { ModelGuide() }
    .sensoryFeedback(.selection, trigger: selected)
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
    case .chat: "What would you like to ask?"
    case .image: "Describe the subject, lighting and framing."
    case .video: "Describe the opening shot, movement and ending."
    case .speech: "Enter the words you want spoken."
    case .effects: "Describe the sound, setting and duration."
    case .music: "Describe the mood, instruments and tempo."
    case .json: "Enter JSON to check it on this device."
    }
  }
}

struct DraftEditor: View {
  let kind: DraftKind
  @Binding var text: String
  @Binding var shelf: DraftShelf
  @State private var added = false
  @State private var invalid = false
  @State private var formatted: String?
  @FocusState private var focused: Bool

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        if kind == .chat && !focused {
          OrbitMark(size: 80).frame(maxWidth: .infinity).padding(.vertical, 12)
        }
        Label(kind == .json ? "Native · JSON formatter" : "Session draft", systemImage: kind.symbol)
          .font(.headline).foregroundStyle(Ink.accent)
        Text(kind.prompt).font(.title2.bold())
        TextField(kind == .json ? "JSON" : "Write a draft", text: $text, axis: .vertical)
          .lineLimit(5...12).focused($focused)
          .autocorrectionDisabled().textInputAutocapitalization(.never)
          .font(kind == .json ? .system(.body, design: .monospaced) : .body)
          .padding().background(Ink.surface, in: RoundedRectangle(cornerRadius: Ink.corner))
          .accessibilityIdentifier("draft")
          .onChange(of: text) { _, _ in
            formatted = nil
            if !text.isEmpty { added = false }
            invalid = false
          }
        if kind == .chat {
          Text("No model connected. Keep a draft here while you explore the app.")
            .font(.subheadline).foregroundStyle(Ink.detail)
        }
        if kind == .json {
          Button("Check and format") {
            focused = false
            do {
              formatted = try JSONTool.format(text)
              invalid = false
            } catch {
              invalid = true
            }
          }.buttonStyle(.bordered).controlSize(.large)
          if let formatted {
            Text("Formatted preview").font(.headline)
            Text(
              "The original draft is unchanged. Parsing can normalize numbers and duplicate keys."
            )
            .font(.footnote).foregroundStyle(Ink.detail)
            Text(formatted).font(.system(.body, design: .monospaced)).textSelection(.enabled)
          }
          if invalid {
            Text("Check the JSON syntax and the 32 KB size limit.").foregroundStyle(.red)
          }
        }
        Button("Add to Library") {
          if shelf.add(text, kind: kind) {
            focused = false
            text = ""
            added = true
          }
        }.buttonStyle(PrimaryAction())
          .disabled(
            text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              || text.utf8.count > DraftShelf.byteLimit
              || shelf.entries.count >= DraftShelf.capacity)
        Text(
          text.utf8.count > DraftShelf.byteLimit
            ? "Shorten this draft to 32 KB."
            : shelf.entries.count >= DraftShelf.capacity
              ? "Library full. Remove a draft to add another."
              : "Drafts stay in memory for this session only."
        )
        .font(.footnote).foregroundStyle(Ink.detail)
        if added { Text("Added to Library").font(.callout.bold()).foregroundStyle(Ink.accent) }
      }.padding(Ink.edge)
    }
    .background(Ink.canvas)
    .scrollDismissesKeyboard(.interactively)
    .onChange(of: shelf.entries.count) { _, count in if count == 0 { added = false } }
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button("Done") { focused = false }
      }
    }
  }
}

struct DraftLibrary: View {
  @Binding var shelf: DraftShelf
  @State private var search = ""
  @State private var removing: Draft?
  var body: some View {
    List {
      Section("This session") {
        ForEach(
          shelf.entries.filter {
            search.isEmpty || $0.text.localizedCaseInsensitiveContains(search)
          }
        ) { entry in
          NavigationLink {
            ScrollView {
              Text(entry.text).textSelection(.enabled).frame(
                maxWidth: .infinity, alignment: .leading
              ).padding()
            }.navigationTitle(entry.kind.rawValue).navigationBarTitleDisplayMode(.inline)
          } label: {
            Label {
              VStack(alignment: .leading) {
                Text(entry.text).lineLimit(2)
                Text(entry.kind.rawValue).font(.caption).foregroundStyle(Ink.detail)
              }
            } icon: {
              Image(systemName: entry.kind.symbol)
            }
          }.swipeActions {
            Button("Remove", role: .destructive) { removing = entry }
          }
        }
      }
    }
    .overlay {
      if shelf.entries.isEmpty {
        ContentUnavailableView(
          "No drafts yet", systemImage: "books.vertical",
          description: Text("Add a draft from Chat, Create or OmniCode."))
      } else if !search.isEmpty
        && !shelf.entries.contains(where: { $0.text.localizedCaseInsensitiveContains(search) })
      {
        ContentUnavailableView.search(text: search)
      }
    }
    .searchable(text: $search)
    .confirmationDialog(
      "Remove this draft?",
      isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
      presenting: removing
    ) { entry in
      Button("Remove draft", role: .destructive) { shelf.remove(id: entry.id) }
    }
  }
}
