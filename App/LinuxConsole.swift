#if OMNI_C
  import SwiftUI

  struct LinuxConsole: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var machine: LinuxMachine?
    @State private var work: Task<Void, Never>?
    @State private var pending: LinuxDisk?
    @State private var history: [Entry] = []
    @State private var line = ""
    @State private var notice = ""
    @State private var persistent = false
    @State private var second = false
    @State private var erase = false
    @State private var report = false
    @State private var confirm = false
    @State private var help = false
    @FocusState private var typing: Bool
    private var effects = Feedback()
    private struct Entry: Identifiable {
      let id = UUID()
      let input: String
      let output: String
    }
    private var allowed: Bool { session.active && !session.vault.locked }
    private var running: Bool { machine != nil }
    private var busy: Bool { work != nil }
    private var disk: LinuxDisk? {
      second ? session.vault.shelf.secondLinuxDisk : session.vault.shelf.linuxDisk
    }

    var body: some View {
      NavigationStack {
        VStack(spacing: 14) {
          HStack(spacing: 12) {
            Image(systemName: "cpu.fill").font(.title)
            VStack(alignment: .leading, spacing: 4) {
              Text("OmniCode C").font(.headline)
              Text("RV64 · 64 MiB RAM · Offline").font(.caption)
            }
            Spacer()
            if busy {
              ProgressView().tint(.white)
            } else if running {
              Label("Live", systemImage: "waveform").foregroundStyle(.mint).font(.caption.bold())
            }
          }.foregroundStyle(.white).padding(16)
            .background(
              LinearGradient(
                colors: [
                  Color(red: 0.05, green: 0.1, blue: 0.22),
                  Color(red: 0.08, green: 0.36, blue: 0.36),
                ], startPoint: .leading, endPoint: .trailing),
              in: RoundedRectangle(cornerRadius: 18))
          if !notice.isEmpty { Text(notice).font(.footnote).foregroundStyle(Ink.detail) }
          if running { terminal } else { launcher }
        }.padding(.horizontal, 16).padding(.bottom, 12).background(Ink.canvas)
          .animation(effects.step, value: running)
          .navigationTitle("Linux console").navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button(running || pending != nil ? "Stop" : "Done") {
                if running || pending != nil { confirm = true } else { dismiss() }
              }.disabled(busy && !running).accessibilityIdentifier("consoleDone")
            }
            ToolbarItem(placement: .primaryAction) {
              Button("Commands", systemImage: "questionmark.circle") { help = true }
            }
          }
          .alert("Console commands", isPresented: $help) {
            Button("OK", role: .cancel) {}
          } message: {
            Text(
              "Try uname -sm, pwd, ls /bin, id, date, free, ps or df. Use write note hello, cat note and wc note for /omni_note. File names accept letters, numbers, dashes and underscores. No shell scripts or project files."
            )
          }
          .alert("Discard this session?", isPresented: $confirm) {
            Button("Discard changes", role: .destructive) { stop() }
            Button("Cancel", role: .cancel) {}
          } message: {
            Text("Your last saved disk will stay unchanged.")
          }
          .interactiveDismissDisabled(running || busy || pending != nil)
          .sensoryFeedback(.selection, trigger: history.first?.id) { _, id in
            id != nil && effects.haptics
          }
      }.privacySensitive()
        .onDisappear { stop() }
        .onChange(of: allowed) { _, ok in
          if !ok {
            stop()
            dismiss()
          }
        }
    }

    private var launcher: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if let pending {
            Text("Disk waiting to save").font(.headline)
            Button("Retry encrypted save") { save(pending) }.buttonStyle(PrimaryAction()).disabled(
              busy || session.vault.busy)
          } else {
            Text("Choose a disk").font(.title2.bold())
            Text(
              "Experimental Linux runs on this device. The console accepts selected commands. No network, shared folders or AI access."
            ).foregroundStyle(Ink.detail)
            VStack(alignment: .leading, spacing: 10) {
              Label("Library disk", systemImage: "lock.shield.fill").font(.headline)
              if session.vault.enabled {
                Picker("Disk", selection: $second) {
                  Text("Disk 1").tag(false)
                  Text("Disk 2").tag(true)
                }.pickerStyle(.segmented).disabled(busy)
                  .onChange(of: second) { _, _ in notice = "" }
                Text(
                  "4 MiB root · \(disk?.changedKiB ?? 0) of 1,024 KiB changed. Save on shutdown. Locking or leaving discards unsaved changes."
                ).font(.subheadline)
                Button(disk == nil ? "Create disk & boot" : "Resume disk") { boot(true) }
                  .buttonStyle(PrimaryAction()).disabled(busy || session.vault.busy)
                if disk != nil {
                  Button("Erase disk", role: .destructive) { erase = true }.disabled(
                    busy || session.vault.busy
                  )
                  .alert(second ? "Erase Disk 2?" : "Erase Disk 1?", isPresented: $erase) {
                    Button("Erase", role: .destructive) { save(nil) }
                    Button("Cancel", role: .cancel) {}
                  } message: {
                    Text("This permanently deletes the saved Linux files on this disk.")
                  }
                }
              } else {
                Text("Enable the encrypted Library in Settings to keep disk changes.").font(
                  .subheadline)
              }
            }.frame(maxWidth: .infinity, alignment: .leading).padding().panel(outlined: true)
            Button("Boot temporary Linux", systemImage: "power") { boot(false) }
              .buttonStyle(.borderedProminent).controlSize(.large).disabled(busy)
              .accessibilityIdentifier("linuxBoot")
            Text("Temporary changes disappear on shutdown.").font(.footnote).foregroundStyle(
              Ink.detail)
            #if OMNI_C_REPORT
              Button("View build report", systemImage: "chart.bar") { report = true }
                .disabled(busy).accessibilityIdentifier("linuxReport")
                .sheet(isPresented: $report) { LinuxLab() }
            #endif
          }
        }.padding(.vertical, 6)
      }
    }

    private var terminal: some View {
      VStack(spacing: 10) {
        HStack {
          Label(
            persistent ? (second ? "Disk 2" : "Disk 1") : "Temporary",
            systemImage: persistent ? "lock.shield" : "clock")
          Spacer()
          Button(persistent ? "Save & shut down" : "Shut down") { shutdown() }.buttonStyle(
            .bordered
          )
          .disabled(busy).accessibilityIdentifier("linuxShutdown")
        }.font(.subheadline)
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(history) { entry in
              VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: "$ " + entry.input).foregroundStyle(.mint)
                Text(verbatim: entry.output).foregroundStyle(.white).textSelection(.enabled)
              }.transition(.opacity)
            }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
        }.font(.callout.monospaced()).background(
          Color(red: 0.04, green: 0.08, blue: 0.13), in: RoundedRectangle(cornerRadius: 18)
        )
        .id(history.first?.id)
        ScrollView(.horizontal, showsIndicators: false) {
          HStack {
            ForEach(LinuxCommand.examples, id: \.self) { example in
              Button(example) { line = example }.buttonStyle(.bordered).font(.footnote.monospaced())
            }
          }
        }
        HStack {
          Text("$").foregroundStyle(Ink.accent)
          TextField("Command", text: $line).focused($typing).textInputAutocapitalization(.never)
            .autocorrectionDisabled().onSubmit { submit() }
          Button("Send", systemImage: "arrow.up.circle.fill") { submit() }.labelStyle(.iconOnly)
            .font(.title)
            .accessibilityIdentifier("linuxSend").disabled(busy || line.isEmpty)
        }.font(.body.monospaced()).padding(12).panel(selected: typing, outlined: true)
      }
    }

    private func stop() {
      work?.cancel()
      work = nil
      machine = nil
      history = []
      pending = nil
      line = ""
      notice = ""
      persistent = false
    }

    private func boot(_ keep: Bool) {
      guard allowed, !busy, !running, !keep || session.vault.enabled else { return }
      let vm = LinuxMachine()
      let saved = keep ? disk : nil
      notice = "Starting Linux…"
      work = Task {
        do {
          let name = try await vm.boot(saved)
          guard allowed, !Task.isCancelled else { return }
          machine = vm
          persistent = keep
          notice = ""
          history = [Entry(input: "uname -sm", output: name)]
          work = nil
        } catch { failed() }
      }
    }

    private func submit() {
      guard allowed, !busy, let machine else { return }
      guard let request = try? LinuxCommand(line) else {
        notice = "Unsupported command. Open Commands for examples."
        return
      }
      let input = line
      typing = false
      line = ""
      notice = ""
      work = Task {
        do {
          let result = try await machine.send(request)
          guard allowed, !Task.isCancelled else { return }
          withAnimation(effects.selection) {
            history =
              [Entry(input: input, output: result.isEmpty ? "(no output)" : result)]
              + history.prefix(7)
          }
          work = nil
        } catch { failed() }
      }
    }

    private func failed() {
      guard !Task.isCancelled, allowed else { return }
      stop()
      notice = "Linux stopped. Check the disk and session limits. The last saved disk is unchanged."
    }

    private func shutdown() {
      guard allowed, !busy, let machine else { return }
      typing = false
      notice = "Syncing disk…"
      work = Task {
        do {
          let snapshot = try await machine.shutdown()
          guard allowed, !Task.isCancelled else { return }
          self.machine = nil
          history = []
          line = ""
          work = nil
          if persistent { save(snapshot) } else { notice = "Temporary session ended." }
        } catch { failed() }
      }
    }

    private func save(_ snapshot: LinuxDisk?) {
      guard allowed, session.vault.enabled, !busy else { return }
      pending = snapshot
      notice = snapshot == nil ? "Erasing disk…" : "Saving encrypted disk…"
      work = Task {
        guard !Task.isCancelled, allowed, session.vault.enabled else { return }
        let change = session.vault.change({ shelf in
          if second { shelf.secondLinuxDisk = snapshot } else { shelf.linuxDisk = snapshot }
        })
        await change?.value
        guard !Task.isCancelled, allowed else { return }
        work = nil
        if disk == snapshot {
          pending = nil
          notice = snapshot == nil ? "Disk erased" : "Saved to encrypted Library"
        } else {
          notice = "Disk not saved. Check free space and retry."
        }
      }
    }
  }
#endif
