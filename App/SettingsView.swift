import SwiftUI

struct SettingsView: View {
  let session: Session
  let count: Int
  @Binding var showModels: Bool
  let clear: () -> Void
  @State private var confirm = false
  var body: some View {
    Form {
      Section("Workspace") {
        NavigationLink {
          PrivacyCenter(session: session)
        } label: {
          Label("Privacy Center", systemImage: "hand.raised")
        }
        Button {
          showModels = true
        } label: {
          Label("Models and providers", systemImage: "cpu")
        }
      }
      Section("Appearance") { AppearancePicker() }
      Section {
        LabeledContent("Session drafts", value: String(count))
        Button("Clear drafts and editors", role: .destructive) { confirm = true }
          .confirmationDialog(
            "Clear all drafts and editor text?", isPresented: $confirm, titleVisibility: .visible
          ) {
            Button("Clear everything", role: .destructive, action: clear)
          }
      } footer: {
        Text("Drafts live in memory and disappear when the app process ends.")
      }
      Section("About") {
        LabeledContent("OmniAI", value: "Development preview")
        LabeledContent("License", value: "MIT")
        if !session.offline && !session.saveFailed,
          let url = URL(string: "https://github.com/yosnuffyyy/OmniAI")
        {
          Link("Open source on GitHub", destination: url)
        }
      }
    }
  }
}

struct PrivacyCenter: View {
  let session: Session
  @State private var proposed: Bool
  @State private var verified = false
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
      }
      Section("On this device") {
        if verified {
          Benefit(
            title: "Privacy setting encrypted",
            detail: "Saved and verified in this iPhone’s Keychain.")
        }
        Label("No account or analytics", systemImage: "person.crop.circle")
        Label("No connected providers", systemImage: "network")
        Label("No stored API keys", systemImage: "key")
      }
    }.disabled(session.saving)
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
        if local {
          Section("On this iPhone") {
            Label("No models installed", systemImage: "iphone")
            Text(
              "Local AI needs no API key. Model installation is still in development. You can draft and format JSON now."
            )
            .foregroundStyle(Ink.detail)
          }
        } else {
          Section {
            Text(
              "Provider connections aren’t available yet. No keys are collected. Cloud requests may cost money."
            )
            TextField("Filter providers", text: $search)
              .autocorrectionDisabled()
          }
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
                  }
                }.navigationTitle(provider)
              }
            }
          }
        }
      }
      .navigationTitle("Models").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }.accessibilityIdentifier("closeGuide")
        }
      }
    }
  }
}
