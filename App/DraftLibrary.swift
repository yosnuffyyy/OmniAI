import SwiftUI

struct DraftLibrary: View {
  @Binding var shelf: DraftShelf
  let session: Session
  let openChat: () -> Void
  @Environment(LibraryVault.self) private var vault
  @State private var search = ""
  @State private var kind: DraftKind?
  @State private var favorites = false
  @State private var oldest = false
  @State private var removing: Draft?

  private var effects = Feedback()
  private var filtered: Bool { favorites || kind != nil || oldest }

  var body: some View {
    let entries = shelf.matches(
      search: search, kind: kind, favoritesOnly: favorites, oldestFirst: oldest)
    List {
      if !entries.isEmpty {
        Section {
          ForEach(entries) { entry in
            NavigationLink {
              DraftDetail(shelf: $shelf, id: entry.id, session: session, openChat: openChat)
            } label: {
              HStack(spacing: 12) {
                Glyph(symbol: entry.kind.symbol)
                VStack(alignment: .leading, spacing: 4) {
                  Text(verbatim: entry.text).lineLimit(2)
                  Text(
                    entry.media?.state.rawValue ?? entry.conversation?.model ?? entry.kind.rawValue
                  ).font(.caption)
                    .foregroundStyle(Ink.detail)
                }
                if entry.favorite {
                  Spacer()
                  Image(systemName: "star.fill").foregroundStyle(Ink.accent).accessibilityLabel(
                    "Favorite")
                }
              }.padding(.vertical, 6)
            }
            .swipeActions(edge: .leading) {
              Button(
                entry.favorite ? "Unfavorite" : "Favorite",
                systemImage: entry.favorite ? "star.slash" : "star"
              ) {
                shelf.toggleFavorite(id: entry.id)
              }.tint(Ink.accent)
            }
            .swipeActions(allowsFullSwipe: false) {
              Button("Remove", role: .destructive) { removing = entry }
            }
          }
        } header: {
          VStack(alignment: .leading, spacing: 8) {
            HStack {
              Text(
                favorites
                  ? "Favorites"
                  : kind?.rawValue ?? (vault.enabled ? "Encrypted Library" : "This session"))
              Spacer()
              Text("\(entries.count)").monospacedDigit().contentTransition(.numericText())
                .accessibilityLabel("\(entries.count) results")
            }
            if search.isEmpty && !favorites && kind == nil {
              ProgressView(value: Double(entries.count), total: Double(DraftShelf.capacity))
                .tint(entries.count == DraftShelf.capacity ? Ink.danger : Ink.accent)
                .accessibilityLabel("Library capacity")
                .accessibilityValue("\(entries.count) of \(DraftShelf.capacity) slots used")
            }
          }.animation(effects.selection, value: entries.count)
        } footer: {
          VStack(alignment: .leading, spacing: 4) {
            Text("\(shelf.entries.count) of \(DraftShelf.capacity) slots used").monospacedDigit()
            Label(
              vault.enabled ? "Encrypted on this iPhone." : "Available until this session ends.",
              systemImage: vault.enabled ? "lock.fill" : "clock")
          }
        }.listRowBackground(Ink.surface)
      }
    }
    .workspaceCanvas()
    .overlay {
      if shelf.entries.isEmpty {
        ContentUnavailableView {
          Label("No drafts yet", systemImage: "books.vertical").foregroundStyle(Ink.accent)
        } description: {
          Text("Add a draft from Chat, Create or OmniCode.")
        }
      } else if entries.isEmpty {
        ContentUnavailableView {
          Label("No matching drafts", systemImage: "magnifyingglass")
        } actions: {
          Button("Show all drafts") { reset() }
        }
      }
    }
    .searchable(text: $search, prompt: "Find a draft")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Toggle("Favorites only", isOn: $favorites)
          Picker("Type", selection: $kind) {
            Text("All types").tag(nil as DraftKind?)
            ForEach(DraftKind.allCases, id: \.self) { item in
              Label(item.rawValue, systemImage: item.symbol).tag(Optional(item))
            }
          }.pickerStyle(.menu)
          Picker("Sort", selection: $oldest) {
            Text("Newest first").tag(false)
            Text("Oldest first").tag(true)
          }
          if filtered { Button("Reset filters") { reset() } }
        } label: {
          Label(
            "Filter and sort",
            systemImage: filtered
              ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }.disabled(shelf.entries.isEmpty)
      }
    }
    .confirmationDialog(
      "Remove this draft?",
      isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
      presenting: removing
    ) { entry in
      Button("Remove draft", role: .destructive) { shelf.remove(id: entry.id) }
    }
  }

  private func reset() {
    search = ""
    favorites = false
    oldest = false
    kind = nil
  }
}

private struct DraftDetail: View {
  @Binding var shelf: DraftShelf
  let id: UUID
  let session: Session
  let openChat: () -> Void
  @State private var connect = false
  @State private var resume = false
  @State private var localIssue = false

  var body: some View {
    if let item = shelf.entries.first(where: { $0.id == id }) {
      ScrollView {
        if let job = item.media { SavedMedia(item: item, job: job, session: session) }
        if let history = item.conversation {
          if let model = history.local {
            Button("Resume on device") { resume = true }.buttonStyle(PrimaryAction()).padding(
              .horizontal
            )
            .disabled(session.chat.busy || !session.canUseLocal)
            .confirmationDialog(
              "Open with " + model.rawValue + "?", isPresented: $resume, titleVisibility: .visible
            ) {
              Button("Resume saved chat") {
                Task {
                  do {
                    try await session.chat.selectLocal(model, session: session)
                    guard session.canUseLocal, session.chat.resume(item) else {
                      throw LocalIssue.unavailable
                    }
                    openChat()
                  } catch { localIssue = true }
                }
              }
            } message: {
              Text("This replaces unsaved turns. No data leaves your device.")
            }
            if localIssue {
              Text("Check that the original model is available under Models → Local.").padding()
            }
          } else if session.chat.provider == history.provider && session.chat.model == history.model
          {
            Button("Resume chat") { resume = true }.buttonStyle(PrimaryAction()).padding(
              .horizontal
            )
            .disabled(session.chat.busy || !session.canUseCloud)
            .confirmationDialog(
              "Replace the active chat?", isPresented: $resume, titleVisibility: .visible
            ) {
              Button("Resume saved chat") {
                if session.canUseCloud && session.chat.resume(item) { openChat() }
              }
            } message: {
              Text(
                "Unsaved turns in the active chat will be lost. Nothing is sent until you confirm a new message."
              )
            }
          } else if session.offline {
            Text("Turn off Offline Only in Privacy Center to resume online.").font(.footnote)
              .padding()
          } else if let provider = history.provider {
            Button("Connect to resume") { connect = true }.buttonStyle(PrimaryAction()).padding(
              .horizontal
            )
            .sheet(isPresented: $connect) {
              NavigationStack {
                ProviderSetup(
                  target: provider, session: session, preferredModel: history.model
                )
                .toolbar { Button("Done") { connect = false } }
              }
            }
          }
        }
        Text(verbatim: item.displayText)
          .font(item.kind == .json ? .system(.body, design: .monospaced) : .body)
          .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
          .padding(Ink.edge)
      }
      .background(Ink.canvas)
      .navigationTitle(item.kind.rawValue).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button(
            item.favorite ? "Unfavorite" : "Favorite",
            systemImage: item.favorite ? "star.fill" : "star"
          ) {
            shelf.toggleFavorite(id: id)
          }
        }
      }
    }
  }
}
