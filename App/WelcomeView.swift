import SwiftUI

struct WelcomeView: View {
  let begin: () -> Void
  let explore: () -> Void
  @State private var showPrivacy = false
  @State private var revealed = false
  @Environment(\.verticalSizeClass) private var height
  var effects = Feedback()
  private var actions: some View {
    VStack(spacing: 2) {
      Button("Get Started", action: begin).buttonStyle(PrimaryAction())
      Button("Explore models", action: explore).font(.headline).frame(minHeight: 44)
    }
    .frame(maxWidth: 480).padding(.top, 8).padding(.bottom, 6)
  }

  @Environment(\.dynamicTypeSize) private var type
  var body: some View {
    VStack(spacing: 0) {
      GeometryReader { bounds in
        ScrollView {
          VStack(spacing: 0) {
            Spacer(minLength: 20)
            OrbitMark(size: height == .compact ? 84 : 132, animated: true)
            Text("OmniAI")
              .font(.title2.weight(.semibold)).fontDesign(.rounded)
              .foregroundStyle(Ink.accent).padding(.top, 12)
            VStack(spacing: 12) {
              Text("Intelligence.\nOn your terms.")
                .font(.largeTitle.bold()).fontDesign(.rounded)
                .foregroundStyle(Ink.title).accessibilityAddTraits(.isHeader)
              Text("Draft an idea, plan a video or check code. Start right on your iPhone.")
                .font(.subheadline).foregroundStyle(Ink.detail).frame(maxWidth: 322)
            }
            .padding(.top, 24).entry(revealed, delay: 0.04, reduced: effects.reduced)
            Spacer(minLength: 28)
            TrustStrip().entry(revealed, delay: 0.1, reduced: effects.reduced)
            Button("Privacy & open source") { showPrivacy = true }
              .font(.subheadline.weight(.medium)).frame(minHeight: 44)
              .padding(.top, 4)
            Spacer(minLength: 16)
            if type.isAccessibilitySize || height == .compact { actions }
          }
          .multilineTextAlignment(.center)
          .frame(maxWidth: 480)
          .padding(.horizontal, Ink.edge)
          .frame(maxWidth: .infinity)
          .frame(minHeight: max(0, bounds.size.height))
        }
      }
      if !type.isAccessibilitySize && height != .compact { actions.padding(.horizontal, Ink.edge) }
    }
    .background(Ink.canvas)
    .onAppear { revealed = true }
    .sheet(isPresented: $showPrivacy) { PrivacyDetails(offline: true) }
  }
}

extension View {
  fileprivate func entry(_ revealed: Bool, delay: Double, reduced: Bool) -> some View {
    opacity(revealed || reduced ? 1 : 0.35)
      .offset(y: revealed || reduced ? 0 : 8)
      .animation(reduced ? nil : .easeOut(duration: 0.3).delay(delay), value: revealed)
  }
}

struct TrustStrip: View {
  @Environment(\.dynamicTypeSize) private var type
  private var stacked: Bool { type >= .xxLarge }
  var body: some View {
    let layout =
      stacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
    layout {
      item("Open source", symbol: "chevron.left.forwardslash.chevron.right")
      item("No account", symbol: "person.crop.circle")
      item("No analytics", symbol: "chart.bar")
    }
    .accessibilityElement(children: .contain)
  }

  private func item(_ label: LocalizedStringKey, symbol: String) -> some View {
    let layout =
      stacked ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 8))
    return layout {
      Image(systemName: symbol)
        .font(.system(size: 21, weight: .medium)).foregroundStyle(Ink.accent)
        .frame(width: 32, height: 28)
        .overlay(alignment: .bottomTrailing) {
          Image(systemName: "checkmark.circle.fill").font(.system(size: 12, weight: .bold))
            .foregroundStyle(.white, Ink.success).background(Ink.canvas, in: Circle())
            .offset(x: 3, y: 2)
        }.accessibilityHidden(true)
      Text(label).font(stacked ? .body : .footnote.weight(.medium))
        .foregroundStyle(Ink.title).fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: stacked ? .leading : .center)
    .accessibilityElement(children: .combine)
  }
}

struct PrivacyDetails: View {
  let offline: Bool
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    NavigationStack {
      List {
        Section {
          TrustStrip().padding(.vertical, 8)
          Text(
            "You can use this preview without an account. OmniAI includes no ads or usage analytics."
          )
        }.listRowBackground(Ink.surface)
        Section("Encryption and E2EE") {
          Text(
            "Only the saved Offline Only preference is encrypted in this iPhone’s Keychain. Appearance, motion and haptic preferences use ordinary app settings."
          )
          Text(
            "Drafts are held in memory for this session. There’s no saved chat history, app lock or end-to-end encrypted messaging."
          )
          Text(
            "This build has no connected models. A future cloud provider would receive the content needed to answer and may retain it."
          )
        }.listRowBackground(Ink.surface)
        Section("Source and MIT license") {
          let repo = "https://github.com/yosnuffyyy/OmniAI"
          if !offline, let source = URL(string: repo),
            let license = URL(string: repo + "/blob/main/LICENSE")
          {
            Link("View source on GitHub", destination: source)
            Link("Read the MIT license", destination: license)
          } else {
            Text(verbatim: repo).textSelection(.enabled)
            Text(
              "See LICENSE in the repository. External links are disabled while Offline Only is on."
            )
            .font(.footnote).foregroundStyle(Ink.detail)
          }
        }.listRowBackground(Ink.surface)
      }
      .workspaceCanvas()
      .navigationTitle("Privacy & open source").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }.accessibilityIdentifier("closePrivacy")
        }
      }
    }
  }
}

#Preview("Welcome") {
  WelcomeView(begin: {}, explore: {}).tint(Ink.accent)
}
