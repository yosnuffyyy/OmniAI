import SwiftUI

struct ProviderSetup: View {
  let target: Provider
  let session: Session?
  var preferredModel: String? = nil
  @State private var suggestions: [String] = []
  @State private var selecting = false
  @State private var query = ""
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
        if target == .openRouter {
          Text(
            "OpenRouter routes your messages to another provider. Check routing, pricing and retention before sending."
          )
        }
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
        if session.offline, let notice = session.chat.notice {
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
      if model.isEmpty { model = preferredModel ?? target.models.first ?? "" }
      session?.chat.notice = nil
    }
    .sheet(isPresented: $selecting) {
      NavigationStack {
        List {
          Section("Suggested by provider") {
            ForEach(
              suggestions.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) },
              id: \.self
            ) { name in
              Button {
                model = name
                selecting = false
              } label: {
                Text(verbatim: name)
              }
            }
          }
          Section("Examples · Access may vary") {
            ForEach(
              target.models.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) },
              id: \.self
            ) { name in
              Button {
                model = name
                selecting = false
              } label: {
                Text(verbatim: name)
              }
            }
          }
        }.searchable(text: $query).navigationTitle("Model IDs")
          .toolbar { Button("Done") { selecting = false }.accessibilityIdentifier("closeCatalog") }
      }
    }
    .onChange(of: key) { _, _ in suggestions = [] }
    .onChange(of: phase) { _, next in
      if next == .background {
        key = ""
        confirm = false
        suggestions = []
        selecting = false
      }
    }
    .onDisappear {
      key = ""
      if session?.chat.verifying == true || session?.chat.discovering == true {
        session?.chat.stop()
      }
    }
  }

  @ViewBuilder private func controls(_ session: Session) -> some View {
    Section("Model and key") {
      Text("Custom model ID").font(.subheadline.weight(.semibold))
      TextField("Type a model ID", text: $model)
        .textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier(
          "customModel")
      Button("Browse model IDs") {
        query = ""
        selecting = true
      }
      Toggle("Use a saved key", isOn: $saved)
        .onChange(of: saved) { _, _ in
          key = ""
          suggestions = []
        }
      if !saved {
        SecureField("API key", text: $key)
          .autocorrectionDisabled().textInputAutocapitalization(.never)
          .privacySensitive().accessibilityIdentifier("providerKey")
        Toggle("Save or replace key on this iPhone", isOn: $remember)
        if let url = URL(string: target.instructions) {
          Link("Get an API key", destination: url)
        }
      }
      Button(session.chat.discovering ? "Checking models…" : "Find models with this key") {
        suggestions = []
        session.chat.discover(target, supplied: saved ? nil : key, session: session) { items in
          suggestions = items
          query = ""
          selecting = true
        }
      }.disabled(!session.canUseCloud || (!saved && key.isEmpty))
        .accessibilityIdentifier("findModels")
      Text(
        "Queries only this provider with your key. Suggestions may include non-chat models. You can always type a custom ID above."
      ).font(.footnote).foregroundStyle(Ink.detail)
      if let notice = session.chat.notice { Text(notice).font(.callout) }
    }.disabled(session.chat.busy)
    Section {
      if session.chat.busy {
        Button("Stop") { session.chat.stop() }
      } else {
        Button("Verify and connect") {
          guard ModelCatalog.valid(model) else {
            session.chat.notice = ChatIssue.model.rawValue
            return
          }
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
