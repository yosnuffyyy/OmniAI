import SwiftUI
import UniformTypeIdentifiers

struct ProjectHome: View {
  @Binding var json: String
  @Environment(Session.self) private var session
  @State private var project: CodeProject?
  @State private var root: URL?
  @State private var projectName = ""
  @State private var saving = false
  @State private var deleting: SavedProject?
  @State private var query = ""
  @State private var picking = false
  @State private var closing = false
  @State private var focus: Selection?
  @State private var note = ""
  @State private var loading: Task<Void, Never>?
  #if OMNI_C_REPORT
    @State private var showingLab = false
  #endif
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
              Text(projectName).font(.headline).lineLimit(2)
              Text("\(project.files.count) files · Native A").font(.caption).foregroundStyle(
                Ink.detail)
            }
            Spacer()
            Button("Close") { closing = true }
          }
          projectActions(project)
          if !note.isEmpty {
            Label(note, systemImage: "checkmark.circle.fill").foregroundStyle(Ink.success)
              .accessibilityIdentifier("projectNotice")
          }
          HStack {
            Button("New file", systemImage: "doc.badge.plus") { focus = Selection(id: "") }
              .buttonStyle(.bordered)
            Spacer()
            #if OMNI_B
              Button("Terminal", systemImage: "terminal") { focus = Selection(id: "@terminal") }
                .labelStyle(.iconOnly).buttonStyle(.bordered).accessibilityIdentifier(
                  "terminalOpen")
            #endif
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
            session.vault.enabled
              ? "Save to keep files, Git history and undo after closing. Reopened copies are independent of the source folder."
              : "Temporary copy. Enable encrypted Library in Settings to save projects.",
            systemImage: "lock.shield"
          ).font(.footnote).foregroundStyle(Ink.detail)
        } else {
          welcome
        }
      }.frame(maxWidth: 620).padding(Ink.edge).frame(maxWidth: .infinity)
    }.background(Ink.canvas).navigationTitle("OmniCode").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        #if OMNI_C_REPORT
          ToolbarItem(placement: .topBarLeading) {
            Button("Linux Lab", systemImage: "cpu") { showingLab = true }
              .accessibilityIdentifier("linuxLab")
          }
        #endif
        ToolbarItem(placement: .topBarTrailing) {
          NavigationLink("JSON") {
            DraftEditor(kind: .json, text: $json).navigationTitle("JSON")
              .navigationBarTitleDisplayMode(.inline)
          }.accessibilityIdentifier("jsonTool")
        }
      }
      #if OMNI_C_REPORT
        .sheet(isPresented: $showingLab) { LinuxLab() }
      #endif
      .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
        if case .success(let url) = result { load(url) } else { note = "Folder unavailable." }
      }
      .sheet(item: $focus) { selection in
        if let project {
          switch selection.id {
          #if OMNI_B
            case "@terminal":
              TerminalView(
                files: project.files,
                packages: Binding(
                  get: { self.project?.packages ?? [] },
                  set: { next in
                    guard session.active, !session.vault.locked, self.project?.id == project.id
                    else { return }
                    self.project?.setPackages(next)
                  }))
          #endif
          case "@git":
            ProjectGit(project: project, accept: { try accept($0, from: project, git: true) })
          case "@batch":
            ProjectBatch(project: project, root: root, commit: { try accept($0, from: project) })
          default:
            ProjectEditor(
              project: project, path: selection.id, root: root,
              commit: { try accept($0, from: project) })
          }
        }
      }
      .alert("Save encrypted project", isPresented: $saving) {
        TextField("Project name", text: $projectName)
        Button("Cancel", role: .cancel) {}
        Button("Save") { saveProject() }
      } message: {
        Text(
          "Includes all project files, previous versions in Git and one undo checkpoint. Saving updates this project on this iPhone."
        )
      }
      .confirmationDialog(
        "Delete encrypted project and its history?",
        isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
        titleVisibility: .visible, presenting: deleting
      ) { item in
        Button("Delete permanently", role: .destructive) {
          session.vault.change({ $0.removeProject(item.id) })
        }
      }
      .confirmationDialog(
        "Close and discard any unsaved changes?", isPresented: $closing,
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
      savedProjects
      VStack(alignment: .leading, spacing: 10) {
        Label("Read-only import", systemImage: "lock.shield").font(.headline)
        Text(
          "Choose a local folder with up to 32 supported text files. Hidden files and build folders are skipped. Unsaved changes are cleared on close or background."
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
        projectName = url?.lastPathComponent ?? "Orbit sample"
        root = url
        project = next
      } catch {
        if !Task.isCancelled {
          note = (error as? ProjectIssue)?.rawValue ?? ProjectIssue.denied.rawValue
        }
      }
    }
  }
  @ViewBuilder private var savedProjects: some View {
    if session.vault.enabled && !session.vault.shelf.projects.isEmpty {
      Label("Encrypted projects", systemImage: "lock.fill").font(.headline)
      ForEach(session.vault.shelf.projects) { item in
        HStack {
          Button {
            root = nil
            projectName = item.name
            note = ""
            query = ""
            project = item.project
          } label: {
            HStack {
              Glyph(symbol: "folder.fill")
              VStack(alignment: .leading) {
                Text(verbatim: item.name).font(.headline)
                Text("\(item.project.files.count) files · \(item.project.commits.count) commits")
                  .font(.caption).foregroundStyle(Ink.detail)
              }
              Spacer()
            }
          }.disabled(loading != nil)
          Button("Delete project", systemImage: "trash", role: .destructive) { deleting = item }
            .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
        }.padding(12).panel()
      }
    }
  }

  private func projectActions(_ current: CodeProject) -> some View {
    let saved = session.vault.shelf.projects.contains {
      $0.id == current.id && $0.project.revision == current.revision
    }
    return VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("main", systemImage: "arrow.triangle.branch").font(.subheadline.monospaced().bold())
        Spacer()
        Text("\(current.changedPaths.count) changes").font(.caption.bold()).contentTransition(
          .numericText())
      }
      HStack {
        Button("Git") { focus = Selection(id: "@git") }.accessibilityIdentifier("projectGit")
        Button("Multi-file") { focus = Selection(id: "@batch") }.accessibilityIdentifier(
          "projectBatch")
        Spacer()
        Button(saved ? "Saved" : "Save", systemImage: saved ? "checkmark.circle.fill" : "lock.fill")
        {
          if session.vault.enabled {
            saving = true
          } else {
            session.vault.message = "Enable encrypted Library in Settings, then return to save."
          }
        }.disabled(saved)
      }.buttonStyle(.bordered).font(.subheadline)
    }.foregroundStyle(.white).padding(14)
      .background(
        LinearGradient(
          colors: [
            Color(red: 0.17, green: 0.11, blue: 0.36), Color(red: 0.39, green: 0.20, blue: 0.73),
          ], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 18)
      )
      .tint(.white).animation(effects.step, value: current.revision)
  }

  private func accept(_ next: CodeProject, from previous: CodeProject, git: Bool = false) throws {
    guard session.active, !session.vault.locked, project?.revision == previous.revision else {
      throw ProjectIssue.conflict
    }
    project = next
    query = ""
    note = git ? "Committed locally" : "Applied to working copy"
    focus = nil
  }

  private func saveProject() {
    guard let project, session.active, session.vault.enabled, !session.vault.locked,
      !session.vault.busy
    else { return }
    let name = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, name.utf8.count <= 120 else {
      session.vault.message = "Use a project name of 1–120 bytes."
      return
    }
    do {
      var next = session.vault.shelf
      try next.storeProject(project, name: name)
      session.vault.change({ $0 = next }, completed: { note = "Saved to encrypted Library" })
    } catch {
      session.vault.message = (error as? ProjectIssue)?.rawValue ?? ProjectIssue.archive.rawValue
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
