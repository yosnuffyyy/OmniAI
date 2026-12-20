#if OMNI_B
  import OmniWASI
  import SwiftUI

  enum WASIFilter {
    static func run(_ plan: TerminalPlan, packages: Set<PythonPackage> = []) async throws -> (
      String, Int
    ) {
      try plan.execute { code, input in
        let prefix =
          code == "python"
          ? [packages.reduce(UInt8(0)) { $0 | $1.mask }] : Array((code + "\n").utf8)
        let request = prefix + input
        var result = [UInt8](repeating: 0, count: 32768)
        let n =
          code == "python"
          ? omni_python(request, UInt32(request.count), &result, 32768)
          : omni_filter(request, UInt32(request.count), &result, 32768)
        guard n >= 0, n <= result.count else { throw TerminalIssue.guest }
        return Data(result.prefix(Int(n)))
      }
    }
  }

  struct TerminalView: View {
    let files: [String: String]
    @Binding var packages: Set<PythonPackage>
    @State private var directory = ""
    @State private var library = false
    @State private var review: Review?
    private struct Review: Identifiable {
      let id = UUID()
      let line: String
      let plan: TerminalPlan
    }
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var command = ""
    @State private var history: [Entry] = []
    @State private var work: Task<Void, Never>?
    @State private var permitted = false
    @State private var showHelp = false
    @FocusState private var typing: Bool
    var effects = Feedback()
    struct Entry: Identifiable {
      let id = UUID()
      let line: String
      let text: String
      let status: Int
    }

    var body: some View {
      NavigationStack {
        VStack(spacing: 12) {
          HStack {
            Image(systemName: "terminal.fill").font(.title2)
            VStack(alignment: .leading, spacing: 3) {
              Text("OmniCode B").font(.headline)
              Text("Offline · PocketPy · Read only").font(.caption)
            }
            Spacer()
            if work != nil {
              ProgressView().tint(.mint).accessibilityLabel("Running command")
            } else {
              Image(systemName: "lock.shield.fill").foregroundStyle(.mint)
            }
          }.padding(16).foregroundStyle(.white)
            .background(
              LinearGradient(
                colors: [
                  Color(red: 0.12, green: 0.08, blue: 0.27),
                  Color(red: 0.34, green: 0.18, blue: 0.68),
                ], startPoint: .leading, endPoint: .trailing),
              in: RoundedRectangle(cornerRadius: 18))
          if permitted {
            HStack {
              Label(
                directory.isEmpty ? "/project" : "/project/" + directory, systemImage: "folder.fill"
              )
              .font(.footnote.monospaced()).lineLimit(1).truncationMode(.middle)
              Spacer()
              Button {
                typing = false
                library = true
              } label: {
                Label("Packages · \(packages.count)", systemImage: "shippingbox.fill")
              }.font(.subheadline.weight(.medium)).buttonStyle(.bordered).disabled(work != nil)
                .accessibilityIdentifier("packageLibrary")
            }.animation(effects.step, value: packages.count)
            transcript
            shortcuts
            HStack {
              Text("$").foregroundStyle(Ink.accent).bold()
              TextField("Command", text: $command, axis: .vertical).lineLimit(1...4).focused(
                $typing
              ).autocorrectionDisabled().textInputAutocapitalization(.never)
                .accessibilityIdentifier("terminalInput")
              if work != nil {
                Button("Stop", systemImage: "stop.fill") { cancel() }.labelStyle(.iconOnly)
              } else {
                Button("Run command", systemImage: "arrow.up.circle.fill") { run(command) }
                  .labelStyle(
                    .iconOnly
                  ).font(.title)
                  .disabled(command.isEmpty || command.utf8.count > 512)
                  .accessibilityIdentifier("terminalRun")
              }
            }.font(.body.monospaced()).padding(12).panel(selected: typing, outlined: true)
          } else {
            ScrollView {
              VStack(alignment: .leading, spacing: 16) {
                Text("Explore this copy").font(.title2.bold())
                Text(
                  "Allow commands to read \(files.count) project files for this session. Each filter gets only its input. Review project scripts before running them in a Python subset. No network or file writes."
                ).foregroundStyle(Ink.detail)
                Button("Allow read access") { permitted = true }.buttonStyle(PrimaryAction())
                  .accessibilityIdentifier("terminalAllow")
                Text("Closing or leaving the app clears the session.").font(.footnote)
                Text(TerminalPlan.help).font(.footnote.monospaced()).padding().panel()
              }
            }
          }
        }.padding(.horizontal, 16).padding(.bottom, 12).background(Ink.canvas)
          .navigationTitle("Terminal").navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItem(placement: .topBarLeading) {
              Button("Done") {
                end()
                dismiss()
              }.accessibilityIdentifier("terminalDone")
            }
            ToolbarItem(placement: .topBarTrailing) {
              Menu("Options", systemImage: "ellipsis.circle") {
                Button("Commands") { showHelp = true }
                Button("Clear history") { history = [] }
                Button("Revoke access", role: .destructive) { end() }
              }
            }
          }
          .sheet(isPresented: $library) { packageBrowser }
          .sheet(item: $review) { item in
            NavigationStack {
              ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                  Label(item.plan.script ?? "Python", systemImage: "doc.text").font(.headline)
                  Text("Only this source runs. No other files, network or changes to your project.")
                    .font(.subheadline)
                  Text(verbatim: item.plan.input).font(.footnote.monospaced()).textSelection(
                    .enabled)
                }.frame(maxWidth: .infinity, alignment: .leading).padding()
              }.privacySensitive().navigationTitle("Review script").navigationBarTitleDisplayMode(
                .inline
              )
              .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { review = nil } }
                ToolbarItem(placement: .confirmationAction) {
                  Button("Run once") {
                    review = nil
                    run(item.line, approved: item.plan)
                  }
                }
              }
            }
          }
          .alert("Available commands", isPresented: $showHelp) {
            Button("OK", role: .cancel) {}
          } message: {
            Text(TerminalPlan.help)
          }
          .animation(effects.step, value: permitted)
          .sensoryFeedback(.selection, trigger: history.first?.id) { _, id in
            id != nil && effects.haptics
          }
      }.onDisappear { end() }
        .onChange(of: session.active) { _, active in if !active { end() } }
        .onChange(of: session.vault.locked) { _, locked in if locked { end() } }
    }

    private var packageBrowser: some View {
      NavigationStack {
        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            Text(
              "These modules come with the app. Save your project to the encrypted Library to keep your choices."
            ).foregroundStyle(Ink.detail)
            ForEach(PythonPackage.allCases, id: \.self) { item in
              let installed = packages.contains(item)
              VStack(alignment: .leading, spacing: 10) {
                Label(item.pin, systemImage: installed ? "checkmark.circle.fill" : "shippingbox")
                  .font(.headline.monospaced()).foregroundStyle(
                    installed ? Color.green : Ink.accent)
                Text(item.functions).font(.callout.monospaced())
                Button(installed ? "Remove" : "Install") {
                  run("pkg " + (installed ? "remove " : "install ") + item.rawValue)
                }.buttonStyle(.bordered).disabled(work != nil)
                  .accessibilityLabel((installed ? "Remove " : "Install ") + item.rawValue)
                  .accessibilityIdentifier("toggle-" + item.rawValue)
              }.frame(maxWidth: .infinity, alignment: .leading).padding().panel(
                selected: installed, outlined: true
              )
              .animation(effects.step, value: installed)
            }
          }.padding()
        }.background(Ink.canvas).navigationTitle("Offline packages").navigationBarTitleDisplayMode(
          .inline
        )
        .toolbar { Button("Done") { library = false }.accessibilityIdentifier("packagesDone") }
      }
    }

    private var transcript: some View {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 16) {
          if history.isEmpty {
            Label("Ready", systemImage: "checkmark.circle").foregroundStyle(.mint)
            Text("Tap a command below to preview it, then press Run.").foregroundStyle(
              .white.opacity(0.8))
          }
          ForEach(history) { entry in
            VStack(alignment: .leading, spacing: 6) {
              Button {
                command = entry.line
              } label: {
                Text(verbatim: "$ " + entry.line).foregroundStyle(.mint).multilineTextAlignment(
                  .leading)
              }
              Text(verbatim: entry.text.isEmpty ? "(no output)" : entry.text)
                .foregroundStyle(.white).textSelection(.enabled).accessibilityIdentifier(
                  "terminalOutput")
              Text("Exit \(entry.status)").font(.caption.monospacedDigit()).foregroundStyle(
                entry.status == 0 ? Color.mint : Color.orange)
            }.transition(.opacity.combined(with: .offset(y: 6)))
            Divider().overlay(.white.opacity(0.2))
          }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
          .animation(effects.selection, value: history.first?.id)
      }.scrollDismissesKeyboard(.interactively).font(.callout.monospaced())
        .background(
          Color(red: 0.075, green: 0.067, blue: 0.12), in: RoundedRectangle(cornerRadius: 18)
        ).privacySensitive()
        .id(history.first?.id)
    }

    private var shortcuts: some View {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack {
          ForEach(
            [
              "ls | wc -l", "python -c 'print(sum(range(6)))'", "pkg list", "find .", "pwd", "ls",
              "find . | grep swift", "find . | head -n 5",
            ],
            id: \.self
          ) { sample in
            Button(sample) { command = sample }.font(.footnote.monospaced()).buttonStyle(.bordered)
          }
        }
      }
    }
    private func cancel() {
      work?.cancel()
      work = nil
    }
    private func end() {
      cancel()
      permitted = false
      history = []
      directory = ""
      library = false
      review = nil
      command = ""
    }
    private func run(_ line: String, approved: TerminalPlan? = nil) {
      guard work == nil, permitted, session.active, !session.vault.locked else { return }
      let installed = packages
      command = ""
      typing = false
      work = Task {
        defer { if !Task.isCancelled { work = nil } }
        let entry: Entry
        do {
          try Task.checkCancellation()
          guard permitted, session.active, !session.vault.locked else { return }
          let plan =
            try approved
            ?? TerminalPlan(line, files: files, directory: directory, packages: installed)
          if approved == nil, plan.script != nil {
            review = Review(line: line, plan: plan)
            return
          }
          let (text, status) = try await WASIFilter.run(plan, packages: installed)
          guard !Task.isCancelled, permitted, session.active, !session.vault.locked else { return }
          directory = plan.directory
          if let next = plan.selection { packages = next }
          entry = Entry(line: line, text: text, status: status)
        } catch {
          entry = Entry(
            line: line, text: (error as? TerminalIssue)?.rawValue ?? "Stopped", status: 2)
        }
        guard !Task.isCancelled, permitted, session.active, !session.vault.locked else { return }
        history = [entry] + history.prefix(7)
      }
    }
  }
#endif
