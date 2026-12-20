#if OMNI_B
  import OmniWASI
  import SwiftUI

  enum WASIFilter {
    static func run(_ plan: TerminalPlan) async throws -> (String, Int) {
      try plan.execute { code, input in
        let request = Array((code + "\n").utf8) + input
        var result = [UInt8](repeating: 0, count: 32768)
        let n = omni_filter(request, UInt32(request.count), &result, 32768)
        guard n >= 0, n <= result.count else { throw TerminalIssue.guest }
        return Data(result.prefix(Int(n)))
      }
    }
  }

  struct TerminalView: View {
    let files: [String: String]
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
              Text("Experimental · WASI · Read only").font(.caption)
            }
            Spacer()
            Image(systemName: "lock.shield.fill").foregroundStyle(.mint)
          }.padding(16).foregroundStyle(.white)
            .background(
              LinearGradient(
                colors: [
                  Color(red: 0.12, green: 0.08, blue: 0.27),
                  Color(red: 0.34, green: 0.18, blue: 0.68),
                ], startPoint: .leading, endPoint: .trailing),
              in: RoundedRectangle(cornerRadius: 18))
          if permitted {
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
                Button("Run command", systemImage: "arrow.up.circle.fill") { run() }.labelStyle(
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
                  "Allow commands to read \(files.count) project files for this session. Each filter gets only its input. No network, shell scripts or file writes."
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

    private var transcript: some View {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 16) {
          if history.isEmpty {
            Label("Ready in /project", systemImage: "checkmark.circle").foregroundStyle(.mint)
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
            ["ls | wc -l", "find .", "pwd", "ls", "find . | grep swift", "find . | head -n 5"],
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
      command = ""
    }
    private func run() {
      guard work == nil, permitted, session.active, !session.vault.locked else { return }
      let line = command
      command = ""
      typing = false
      work = Task {
        defer { if !Task.isCancelled { work = nil } }
        let entry: Entry
        do {
          let plan = try TerminalPlan(line, files: files)
          let (text, status) = try await WASIFilter.run(plan)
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
