#if OMNI_C_REPORT
  import SwiftUI

  struct LinuxLab: View {
    @Environment(\.dismiss) private var dismiss
    @State private var recovery = false
    private var effects = Feedback()
    private static let report: LinuxReport? = {
      guard let url = Bundle.main.url(forResource: "LinuxRun", withExtension: "json"),
        let data = try? Data(contentsOf: url)
      else { return nil }
      return LinuxReport(data)
    }()

    var body: some View {
      NavigationStack {
        ScrollView {
          if let report = Self.report {
            VStack(alignment: .leading, spacing: 16) {
              VStack(alignment: .leading, spacing: 12) {
                Label("OmniCode C · RISC-V 64", systemImage: "cpu.fill").font(.headline)
                Text("Linux boot report").font(.title.bold())
                Text("Measured on GitHub Actions. No Linux guest runs on this phone.").font(
                  .subheadline)
              }.frame(maxWidth: .infinity, alignment: .leading).padding(18).foregroundStyle(.white)
                .background(
                  LinearGradient(
                    colors: [
                      Color(red: 0.07, green: 0.12, blue: 0.27),
                      Color(red: 0.13, green: 0.25, blue: 0.51),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing),
                  in: RoundedRectangle(cornerRadius: 20))
              Picker("Boot type", selection: $recovery) {
                Text("First boot").tag(false)
                Text("Recovery").tag(true)
              }.pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: recovery) { _, _ in effects.haptics }
              VStack(alignment: .leading, spacing: 12) {
                Label(
                  recovery ? "Restored disk" : "Clean disk",
                  systemImage: recovery ? "arrow.counterclockwise.circle.fill" : "power.circle.fill"
                )
                .font(.headline).foregroundStyle(Ink.accent)
                Text("\(recovery ? report.recovery : report.boot) ms")
                  .font(.largeTitle.bold().monospacedDigit())
                  .contentTransition(effects.reduced ? .identity : .numericText())
                  .accessibilityIdentifier("bootDuration")
                Text("From launch to the first command result").font(.footnote).foregroundStyle(
                  Ink.detail)
                Divider()
                result("Linux riscv64 responded")
                if recovery {
                  result("Modified checkpoint rejected")
                  result("Saved test file recovered")
                } else {
                  result("Test file written and synced")
                }
                result("Powered off cleanly")
              }.frame(maxWidth: .infinity, alignment: .leading).padding().panel(outlined: true)
                .animation(effects.step, value: recovery)
              Text("Across both runs").font(.headline)
              VStack(spacing: 12) {
                metric("Peak memory", "\(report.peakKiB) KiB")
                metric("Encrypted disk changes", "\(report.checkpointBytes) bytes")
                metric("Largest console log", "\(report.consoleBytes) bytes")
              }.padding().panel()
              Label(
                "64 MiB guest RAM · 4 MiB root disk · No network or project access. The test discards its disk and key.",
                systemImage: "lock.shield"
              )
              .font(.footnote).foregroundStyle(Ink.detail)
            }.padding(Ink.edge).frame(maxWidth: 600)
          } else {
            ContentUnavailableView("Report unavailable", systemImage: "doc.questionmark")
          }
        }.background(Ink.canvas).navigationTitle("Linux Lab").navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItem(placement: .confirmationAction) {
              Button("Done") { dismiss() }.accessibilityIdentifier("labDone")
            }
          }
      }
    }

    private func result(_ title: String) -> some View {
      Label {
        Text(title)
      } icon: {
        Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.success)
      }
      .font(.subheadline).transition(.opacity)
    }

    private func metric(_ title: String, _ value: String) -> some View {
      ViewThatFits(in: .horizontal) {
        HStack {
          Text(title).fixedSize()
          Spacer()
          Text(value).fixedSize().bold()
        }
        VStack(alignment: .leading) {
          Text(title)
          Text(value).bold()
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.font(.subheadline.monospacedDigit()).accessibilityElement(children: .combine)
    }
  }
#endif
