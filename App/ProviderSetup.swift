import SwiftUI

struct ProviderSetup: View {
  let target: Provider
  let session: Session?
  @State private var model = ""
  @State private var key = ""
  @State private var remember = false
  @State private var saved = false
  @State private var confirm = false
  @State private var deleting = false
  @Environment(\.scenePhase) private var phase

  var body: some View {
    Form {
      Section("Destination") {
        Text(verbatim: target.host).font(.callout.monospaced()).textSelection(.enabled)
        if target == .qwen {
          Text(
            "Singapore pay-as-you-go keys only. Token Plan and coding subscriptions are not supported."
          )
        }
        Text(
          "Only use a regular API key issued for this exact provider and region. Model access depends on your account."
        )
        .font(.footnote).foregroundStyle(Ink.detail)
      }
      if let session {
        if session.offline {
          Section {
            Text("Turn off Offline Only and save in Settings → Privacy Center to connect.")
          }
        } else {
          controls(session)
        }
        if let notice = session.chat.notice {
          Section { Text(notice).font(.callout) }
        }
        Section {
          Button("Remove saved key", role: .destructive) { deleting = true }
            .disabled(session.chat.busy)
            .confirmationDialog(
              "Remove this provider’s key from this iPhone?", isPresented: $deleting,
              titleVisibility: .visible
            ) {
              Button("Remove key", role: .destructive) {
                key = ""
                session.chat.remove(target)
              }
            } message: {
              Text(
                "This closes the active chat for this provider. Revoke the key at the provider separately."
              )
            }
        }
      } else {
        Text("After setup, open Models in Chat. Enable cloud access in Privacy Center first.")
      }
    }
    .workspaceCanvas().navigationTitle(target.rawValue).navigationBarTitleDisplayMode(.inline)
    .onAppear {
      model = target.models.first ?? ""
      session?.chat.notice = nil
    }
    .onChange(of: phase) { _, next in
      if next == .background {
        key = ""
        confirm = false
      }
    }
    .onDisappear {
      key = ""
      if session?.chat.verifying == true { session?.chat.stop() }
    }
  }

  @ViewBuilder private func controls(_ session: Session) -> some View {
    Section("Model and key") {
      Picker("Model", selection: $model) {
        ForEach(target.models, id: \.self) { Text($0).tag($0) }
      }
      Toggle("Use a saved key", isOn: $saved)
        .onChange(of: saved) { _, _ in key = "" }
      if !saved {
        SecureField("API key", text: $key)
          .autocorrectionDisabled().textInputAutocapitalization(.never)
          .privacySensitive().accessibilityIdentifier("providerKey")
        Toggle("Save or replace key on this iPhone", isOn: $remember)
        if let url = URL(string: target.instructions) {
          Link("Get an API key", destination: url)
        }
      }
    }.disabled(session.chat.busy)
    Section {
      if session.chat.busy {
        Button("Stop") { session.chat.stop() }
      } else {
        Button("Verify and connect") {
          if !saved {
            do { try target.validate(key) } catch {
              session.chat.notice = (error as? ChatIssue ?? .key).rawValue
              return
            }
          }
          confirm = true
        }
        .disabled(!session.canUseCloud || model.isEmpty || (!saved && key.isEmpty))
        .confirmationDialog(
          "Allow one billable test?", isPresented: $confirm, titleVisibility: .visible
        ) {
          Button("Send test to \(target.rawValue)") {
            session.chat.connect(
              target, model: model, supplied: saved ? nil : key, remember: remember,
              session: session)
            key = ""
          }
        } message: {
          Text(
            "Send “Reply with OK.” to \(model) at \(target.host). The provider may charge you. Requested output limit is 256 tokens. Success starts a new chat and clears the active transcript."
          )
        }
      }
    } footer: {
      Text(
        "After verification, tap Done and return to Chat. Unsaved keys and active chats clear on backgrounding or lock. Saving a key uses this device’s Keychain."
      )
    }
  }
}
