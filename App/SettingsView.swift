import SwiftUI

struct SettingsView: View {
  let session: Session
  let count: Int
  @Binding var showModels: Bool
  let clear: () -> Void
  @State private var confirm = false
  @State private var details = false
  @AppStorage("haptics") private var haptics = true
  @AppStorage("reduceEffects") private var reduceEffects = false
  var body: some View {
    Form {
      Section("Workspace") {
        NavigationLink {
          PrivacyCenter(session: session)
        } label: {
          Label {
            VStack(alignment: .leading, spacing: 3) {
              Text("Privacy Center")
              Text(session.offline ? "Offline Only is on" : "Cloud use allowed later")
                .font(.subheadline).foregroundStyle(Ink.detail)
            }
          } icon: {
            Image(systemName: "hand.raised")
          }
          .accessibilityElement(children: .ignore).accessibilityLabel("Privacy Center")
          .accessibilityValue(session.offline ? "Offline Only is on" : "Cloud use allowed later")
        }
        Button {
          showModels = true
        } label: {
          Label("Models and providers", systemImage: "cpu")
        }
      }.listRowBackground(Ink.surface)
      VaultSettings()
      Section("Look and feel") {
        AppearancePicker()
        Toggle("Haptic feedback", isOn: $haptics)
        Toggle("Reduce app motion", isOn: $reduceEffects)
      }.listRowBackground(Ink.surface)
      Section {
        LabeledContent("Library drafts", value: String(count))
        Button("Clear drafts and editors", role: .destructive) { confirm = true }
          .confirmationDialog(
            "Clear all drafts and editor text?", isPresented: $confirm, titleVisibility: .visible
          ) {
            Button("Clear everything", role: .destructive, action: clear)
          }
      } footer: {
        Text(
          "Clearing removes all Library items and editor text. It leaves the lock setting unchanged."
        )
      }.listRowBackground(Ink.surface)
      Section("About") {
        LabeledContent("OmniAI", value: "Development preview")
        Button("Privacy & open source") { details = true }
      }.listRowBackground(Ink.surface)
    }.workspaceCanvas()
      .sheet(isPresented: $details) {
        PrivacyDetails(offline: session.offline || session.saveFailed)
      }
  }
}

struct PrivacyCenter: View {
  let session: Session
  @State private var proposed: Bool
  @State private var verified = false
  @State private var details = false
  var effects = Feedback()
  init(session: Session) {
    self.session = session
    _proposed = State(initialValue: session.offline)
  }
  var body: some View {
    Form {
      Section {
        OfflineControl(offline: $proposed)
          .onChange(of: proposed) { _, _ in verified = false }
        Button("Save privacy setting") {
          Task { verified = await session.persist(proposed) }
        }.accessibilityIdentifier("savePrivacy")
      }.listRowBackground(Ink.surface)
      Section("On this device") {
        if verified {
          Benefit(
            title: "Privacy setting encrypted",
            detail: "Saved and verified in this iPhone’s Keychain.")
        }
        Label("No account or analytics", systemImage: "person.crop.circle")
        Label("No connected providers", systemImage: "network")
        Label("No stored API keys", systemImage: "key")
        Button("Privacy & open source") { details = true }
      }.listRowBackground(Ink.surface)
    }.workspaceCanvas().disabled(session.saving)
      .sheet(isPresented: $details) {
        PrivacyDetails(offline: session.offline || proposed || session.saveFailed)
      }
      .sensoryFeedback(.success, trigger: verified) { _, new in new && effects.haptics }
      .navigationTitle("Privacy Center").navigationBarTitleDisplayMode(.inline)

  }
}

struct ModelGuide: View {
  @Environment(\.dismiss) private var dismiss
  @State private var local = true
  @State private var search = ""
  private let providers = [
    "QwenCloud", "OpenAI", "Anthropic", "Google Gemini", "DeepSeek", "OpenRouter",
    "Custom HTTPS endpoint",
  ]
  var body: some View {
    NavigationStack {
      List {
        Picker("Model location", selection: $local) {
          Text("Local").tag(true)
          Text("Cloud").tag(false)
        }.pickerStyle(.segmented)
          .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        if local {
          Section("On this iPhone") {
            VStack(alignment: .leading, spacing: 12) {
              Glyph(symbol: "iphone")
              Text("No models installed").font(.title3.bold())
              Text(
                "Local models run on your iPhone without an API key. Installation isn’t available yet."
              ).foregroundStyle(Ink.detail)
              Divider()
              Label("Drafts and JSON tools work now", systemImage: "checkmark.circle.fill")
                .font(.subheadline).foregroundStyle(Ink.success)
            }.padding(.vertical, 10)
          }.listRowBackground(Ink.surface)
        } else {
          Section {
            Text(
              "Provider connections aren’t available yet. No keys are collected. Cloud requests may cost money."
            )
            TextField("Filter providers", text: $search)
              .autocorrectionDisabled()
          }.listRowBackground(Ink.surface)
          Section("Planned providers") {
            let matches = providers.filter {
              search.isEmpty || $0.localizedCaseInsensitiveContains(search)
            }
            if matches.isEmpty { Text("No matching providers") }
            ForEach(matches, id: \.self) { provider in
              NavigationLink(provider) {
                Form {
                  Section("Before connecting") {
                    Text(
                      "Only send content you want this provider to process. Check the provider’s retention policy and pricing first."
                    )
                    if provider == "QwenCloud" {
                      Text(
                        "Token Plan and regular API billing are separate. A coding subscription does not establish general chat access."
                      )
                    }
                    Text("Connection and model verification are pending.")
                  }.listRowBackground(Ink.surface)
                }.workspaceCanvas().navigationTitle(provider)
              }
            }
          }.listRowBackground(Ink.surface)
        }
      }
      .workspaceCanvas()
      .navigationTitle("Models").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }.accessibilityIdentifier("closeGuide")
        }
      }
    }
  }
}
