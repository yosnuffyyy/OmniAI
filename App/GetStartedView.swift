import SwiftUI

struct GetStartedView: View {
  enum Step: Int, CaseIterable {
    case welcome, setup, privacy, ready
    var action: String {
      switch self {
      case .welcome: "Get Started"
      case .setup: "Continue"
      case .privacy: "Save preferences"
      case .ready: "Open workspace"
      }
    }
  }
  let session: Session
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var step = Step.welcome
  @State private var offline = true
  @State private var backwards = false
  @State private var providerGuide = false
  @AccessibilityFocusState private var titleFocused: Bool

  var body: some View {
    VStack(spacing: 0) {
      if step != .welcome {
        HStack {
          if step != .ready {
            Button {
              move(to: step == .privacy ? .setup : .welcome, back: true)
            } label: {
              Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }.accessibilityLabel("Back").disabled(session.saving)
          }
          Spacer()
          ForEach(Step.allCases, id: \.self) { current in
            Capsule().fill(current == step ? Ink.accent : Color.secondary.opacity(0.28))
              .frame(width: current == step ? 24 : 7, height: 7)
          }
          Spacer()
          Color.clear.frame(width: step == .ready ? 0 : 44, height: 44)
        }
        .padding(.horizontal, 10)
      }
      ScrollView {
        VStack(spacing: step == .setup ? 14 : 24) {
          OrbitMark(size: step == .welcome ? 122 : step == .setup ? 56 : 80)
            .padding(.top, step == .welcome ? 38 : 12)
          VStack(spacing: 10) {
            Text(heading)
              .font(.largeTitle.bold()).fontDesign(.rounded)
              .accessibilityAddTraits(.isHeader).accessibilityFocused($titleFocused)
            Text(subtitle).foregroundStyle(Ink.detail).font(.body)
          }.multilineTextAlignment(.center)
          VStack(alignment: .leading, spacing: step == .setup ? 12 : 21) {
            switch step {
            case .welcome:
              Benefit(
                title: "Open source", detail: "Inspect and reuse the code under the MIT license.")
              Benefit(title: "No account required", detail: "Start without an OmniAI login.")
              Benefit(title: "No tracking", detail: "No ads or usage analytics.")
              Label(
                "Your privacy setting will be encrypted in Keychain when you save it.",
                systemImage: "lock"
              )
              .font(.footnote).foregroundStyle(Ink.detail)
            case .setup:
              route(
                title: "Offline Only",
                description: "Draft and check JSON locally. No API key needed.",
                symbol: "iphone", local: true)
              route(
                title: "Allow cloud later",
                description:
                  "Providers receive your input and may charge for requests.",
                symbol: "cloud", local: false)
              Button("Explore providers and models") { providerGuide = true }
                .frame(minHeight: 44)
            case .privacy:
              OfflineControl(offline: $offline)
              Divider()
              Text("Appearance").font(.headline)
              AppearancePicker()
              Text(
                "Drafts live in memory until you clear them or the app closes. No chat history is saved."
              )
              .font(.subheadline).foregroundStyle(Ink.detail)
            case .ready:
              Benefit(
                title: "Privacy setting encrypted",
                detail: "Your choice was saved and read back from this iPhone’s Keychain.")
              Benefit(
                title: session.offline ? "Offline Only is on" : "Cloud use allowed later",
                detail: "No providers are connected. No model downloads have started.")
            }
          }
          .padding(.top, 10)
        }
        .frame(maxWidth: 480)
        .padding(.horizontal, Ink.edge).padding(.bottom, 24)
        .frame(maxWidth: .infinity)
      }
      .id(step)
      .transition(
        reduced
          ? .identity
          : .asymmetric(
            insertion: .move(edge: backwards ? .leading : .trailing).combined(with: .opacity),
            removal: .opacity))
      Button(step.action) {
        switch step {
        case .welcome: move(to: .setup)
        case .setup: move(to: .privacy)
        case .privacy:
          Task { if await session.persist(offline) { move(to: .ready) } }
        case .ready: session.enter()
        }
      }
      .buttonStyle(PrimaryAction())
      .disabled(session.saving)
      .frame(maxWidth: 480)
      .padding(.horizontal, Ink.edge).padding(.vertical, 14)
    }
    .disabled(session.saving)
    .overlay {
      if session.saving { ProgressView("Saving").padding().background(Ink.surface, in: Capsule()) }
    }
    .sheet(isPresented: $providerGuide) { ModelGuide() }
    .sensoryFeedback(.success, trigger: step == .ready) { _, ready in ready }
  }

  private var heading: String {
    switch step {
    case .welcome: "Welcome to OmniAI"
    case .setup: "Choose your path"
    case .privacy: "Make it yours"
    case .ready: "You’re ready"
    }
  }

  private var subtitle: String {
    switch step {
    case .welcome: "One workspace for your ideas, creative projects and code."
    case .setup: "Change this anytime in Privacy Center."
    case .privacy: "Review what stays on your iPhone."
    case .ready: "Start with a draft or open a local tool."
    }
  }

  private func move(to next: Step, back: Bool = false) {
    backwards = back
    withAnimation(reduced ? nil : .snappy(duration: 0.3)) { step = next }
    titleFocused = true
  }

  private func route(title: String, description: String, symbol: String, local: Bool) -> some View {
    Button {
      withAnimation(reduced ? nil : .easeOut(duration: 0.15)) { offline = local }
    } label: {
      HStack(alignment: .top, spacing: 13) {
        Image(systemName: symbol).foregroundStyle(Ink.accent).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 5) {
          Text(title).font(.headline)
          Text(description).font(.subheadline).foregroundStyle(Ink.detail)
        }.frame(maxWidth: .infinity, alignment: .leading)
        Image(systemName: offline == local ? "checkmark.circle.fill" : "circle")
          .foregroundStyle(offline == local ? Ink.accent : Ink.detail)
      }
      .multilineTextAlignment(.leading)
      .padding(16).background(Ink.surface, in: RoundedRectangle(cornerRadius: Ink.corner))
      .overlay(
        RoundedRectangle(cornerRadius: Ink.corner).stroke(
          offline == local ? Ink.accent : .clear, lineWidth: 2))
    }.buttonStyle(.plain).accessibilityLabel(title).accessibilityHint(description)
      .accessibilityAddTraits(offline == local ? .isSelected : [])
  }
}

struct OfflineControl: View {
  @Binding var offline: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("Offline Only").font(.headline).accessibilityHidden(true)
        Spacer()
        Toggle("Offline Only", isOn: $offline)
          .labelsHidden().fixedSize().accessibilityIdentifier("offline")
      }
      Text(
        offline
          ? "Block cloud requests and downloads. Local drafting works without a model."
          : "Allow future provider connections. This preview doesn’t send prompts or collect API keys."
      )
      .font(.subheadline).foregroundStyle(Ink.detail)
    }
  }
}
