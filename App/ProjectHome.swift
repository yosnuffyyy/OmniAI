import SwiftUI
import UniformTypeIdentifiers

struct ProjectHome: View {
  @Binding var json: String
  @Environment(Session.self) private var session
  @State private var project: CodeProject?
  @State private var root: URL?
  @State private var query = ""
  @State private var picking = false
  @State private var closing = false
  @State private var focus: Selection?
  @State private var note = ""
  @State private var loading: Task<Void, Never>?
  @State private var appeared = false
  private struct Selection: Identifiable { let id: String }
  var effects = Feedback()
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if let project {
          HStack {
            Glyph(symbol: "folder.fill")
            VStack(alignment: .leading) {
              Text(root?.lastPathComponent ?? "Orbit sample").font(.headline).lineLimit(2)
              Text("\(project.files.count) files · Native A").font(.caption).foregroundStyle(
                Ink.detail)
            }
            Spacer()
            Button("Close") { closing = true }
          }
          if !note.isEmpty {
            Label(note, systemImage: "checkmark.circle.fill").foregroundStyle(Ink.success)
              .accessibilityIdentifier("projectNotice")
          }
          HStack {
            Button("New file", systemImage: "doc.badge.plus") { focus = Selection(id: "") }
              .buttonStyle(.bordered)
            Spacer()
            Button("Undo", systemImage: "arrow.uturn.backward") { undo() }.disabled(
              !project.canUndo
            )
            .accessibilityIdentifier("undoPatch")
          }
          HStack {
            Image(systemName: "magnifyingglass")
            TextField("Search names and contents", text: $query).autocorrectionDisabled()
              .textInputAutocapitalization(.never)
            if !query.isEmpty {
              Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }.labelStyle(
                .iconOnly)
            }
          }.padding(12).panel(outlined: true)
          let paths = project.search(query)
          if paths.isEmpty { ContentUnavailableView.search(text: query) }
          VStack(spacing: 0) {
            ForEach(paths, id: \.self) { path in
              Button {
                focus = Selection(id: path)
              } label: {
                HStack {
                  Glyph(
                    symbol: path.lowercased().hasSuffix(".json") ? "curlybraces" : "doc.text",
                    size: 36)
                  VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: path).font(.subheadline.weight(.semibold)).foregroundStyle(
                      Ink.title
                    ).lineLimit(3)
                    if !query.isEmpty,
                      let hit = project.files[path]?.split(separator: "\n").first(where: {
                        $0.localizedCaseInsensitiveContains(query)
                      })
                    {
                      Text(verbatim: String(hit.prefix(120))).lineLimit(1).font(
                        .caption.monospaced()
                      ).foregroundStyle(Ink.detail)
                    } else {
                      Text("\(project.files[path]?.utf8.count ?? 0) bytes").font(.caption)
                        .foregroundStyle(Ink.detail)
                    }
                  }
                  Spacer()
                  Image(systemName: "chevron.right").font(.caption.bold())
                }.padding(14).contentShape(Rectangle())
              }.accessibilityLabel(path).accessibilityIdentifier("project." + path)
              if path != paths.last { Divider().padding(.leading, 64) }
            }
          }.panel().animation(effects.selection, value: paths)
          Label(
            "Working copy only. Export files before closing or leaving the app.",
            systemImage: "lock.shield"
          ).font(.footnote).foregroundStyle(Ink.detail)
        } else {
          welcome
        }
      }.frame(maxWidth: 620).padding(Ink.edge).frame(maxWidth: .infinity)
    }.background(Ink.canvas).navigationTitle("OmniCode").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          NavigationLink("JSON") {
            DraftEditor(kind: .json, text: $json).navigationTitle("JSON")
              .navigationBarTitleDisplayMode(.inline)
          }.accessibilityIdentifier("jsonTool")
        }
      }
      .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
        if case .success(let url) = result { load(url) } else { note = "Folder unavailable." }
      }
      .sheet(item: $focus) { selection in
        if let project {
          ProjectEditor(project: project, path: selection.id, root: root) { next in
            guard session.active, !session.vault.locked, self.project?.revision == project.revision
            else { throw ProjectIssue.conflict }
            self.project = next
            query = ""
            note = "Applied to working copy"
            focus = nil
          }
        }
      }
      .confirmationDialog(
        "Discard the working copy and undo history?", isPresented: $closing,
        titleVisibility: .visible
      ) {
        Button("Close project", role: .destructive) {
          project = nil
          root = nil
          query = ""
          note = ""
        }
      }
      .onAppear { appeared = true }
      .onDisappear {
        loading?.cancel()
        loading = nil
      }
      .animation(effects.step, value: project != nil)
      .sensoryFeedback(.success, trigger: project?.revision) { old, new in
        effects.haptics && old != nil && new != nil
      }
  }

  private var welcome: some View {
    VStack(alignment: .leading, spacing: 18) {
      ZStack(alignment: .bottomLeading) {
        LinearGradient(
          colors: [
            Color(red: 0.13, green: 0.09, blue: 0.28), Color(red: 0.34, green: 0.17, blue: 0.67),
          ], startPoint: .bottomLeading, endPoint: .topTrailing)
        VStack(alignment: .leading, spacing: 10) {
          Label("NATIVE A", systemImage: "iphone").font(.caption.bold()).tracking(1.6)
          HStack {
            Text("Local workspace").font(.title2.bold())
            Spacer()
            Image(systemName: "chevron.left.forwardslash.chevron.right").font(.title.bold())
          }
          HStack(spacing: 6) {
            ForEach(0..<5) { i in
              Capsule().fill(i % 2 == 0 ? Color.mint : Color.white.opacity(0.6))
                .frame(width: CGFloat([22, 44, 16, 50, 26][i]), height: 5)
                .scaleEffect(x: appeared || effects.reduced ? 1 : 0.01, anchor: .leading)
                .animation(
                  effects.reduced ? nil : .smooth(duration: 0.35).delay(Double(i) * 0.045),
                  value: appeared)
            }
          }.accessibilityHidden(true)
          Text("Search files, stage a change and review every line before applying.").font(
            .subheadline
          ).padding(.top, 8)
        }.foregroundStyle(.white).padding(20)
      }.clipShape(RoundedRectangle(cornerRadius: 24))
      if loading != nil {
        ProgressView("Reading project…")
      } else {
        Button {
          picking = true
        } label: {
          Label("Import folder", systemImage: "folder.badge.plus")
        }.buttonStyle(PrimaryAction())
        Button {
          load(nil)
        } label: {
          Label("Try sample project", systemImage: "play.circle").frame(
            maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.bordered).accessibilityIdentifier("sampleProject")
      }
      if !note.isEmpty { Text(note).foregroundStyle(Ink.danger) }
      VStack(alignment: .leading, spacing: 10) {
        Label("Read-only import", systemImage: "lock.shield").font(.headline)
        Text(
          "Choose a local folder with up to 32 supported text files. Hidden files and build folders are skipped. Files stay in memory until you close the project or background the app."
        ).font(.footnote)
        Text("File providers may download cloud folders. Choose On My iPhone to stay offline.")
          .font(.footnote)
      }.foregroundStyle(Ink.detail).padding().panel()
    }
  }

  private func load(_ url: URL?) {
    guard loading == nil else { return }
    note = ""
    loading = Task {
      defer { if !Task.isCancelled { loading = nil } }
      do {
        let next: CodeProject
        if let url {
          next = try await ProjectReader.load(url)
        } else {
          next = try CodeProject(files: [
            "config.json": "{\"theme\":\"orbit\",\"enabled\":true}",
            "README.md": "# Orbit\n\nFormat config.json and review the change.",
            "Sources/Orbit.swift": "struct Orbit {\n  let radius: Double\n}\n",
          ])
        }
        try Task.checkCancellation()
        guard session.active, !session.vault.locked else { return }
        root = url
        project = next
      } catch {
        if !Task.isCancelled {
          note = (error as? ProjectIssue)?.rawValue ?? ProjectIssue.denied.rawValue
        }
      }
    }
  }
  private func undo() {
    do {
      try project?.undo()
      query = ""
      note = "Last change undone"
    } catch { note = "" }
  }
}
