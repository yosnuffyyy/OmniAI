import SwiftUI

struct GetStartedView: View {
  let preference: PrivacyPreference
  let gate: RequestGate
  @State private var offline = true
  @State private var saved: Bool?
  @State private var busy = true
  @State private var failed = false
  @State private var editing = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        Image(systemName: "circle.hexagongrid.fill")
          .font(.system(size: 52))
          .foregroundStyle(.tint)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 8) {
          Text(saved == nil ? "Welcome to OmniAI" : "Your privacy settings")
            .font(.largeTitle.bold())
            .accessibilityAddTraits(.isHeader)
          Text("An AI workspace for iPhone. You decide what leaves your device.")
            .foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 18) {
          Benefit("Open source", detail: "Read, modify and share the code under the MIT license.")
          Benefit("No account required", detail: "You can start without an OmniAI login.")
          Benefit("No tracking", detail: "No ads or usage analytics.")
          if saved != nil && !failed {
            Benefit(
              "Privacy setting encrypted",
              detail: "Your saved choice is protected by Keychain on this iPhone.")
          }
        }
        Divider()
        if editing {
          Toggle("Offline Only", isOn: $offline)
            .font(.headline)
            .disabled(busy)
          Text("Keep cloud requests blocked. This preview has no connected AI providers.")
            .font(.subheadline).foregroundStyle(.secondary)
        } else if let saved {
          Label(saved ? "Offline Only is on" : "Offline Only is off", systemImage: "lock.shield")
            .font(.headline)
        }
        if failed {
          Label(
            "Couldn’t verify the setting. Unlock your iPhone and try again.",
            systemImage: "exclamationmark.triangle"
          )
          .foregroundStyle(.primary)
        }
        Text("Development preview · Chat and media storage are still in development.")
          .font(.footnote).foregroundStyle(.secondary)
        if !offline, saved == false, !failed, !editing,
          let url = URL(string: "https://github.com/yosnuffyyy/OmniAI")
        {
          Link("View source on GitHub", destination: url)
        }
      }
      .frame(maxWidth: 500, alignment: .leading)
      .padding(24)
      .frame(maxWidth: .infinity)
    }
    .safeAreaInset(edge: .bottom) {
      Button {
        if failed || editing {
          busy = true
          Task { await synchronize(save: editing && !failed) }
        } else {
          editing = true
        }
      } label: {
        if busy {
          ProgressView().accessibilityLabel("Checking settings")
            .frame(maxWidth: .infinity)
        } else {
          Text(
            failed
              ? "Retry"
              : editing
                ? "Save privacy setting" : saved == nil ? "Get Started" : "Edit privacy setting"
          )
          .font(.headline).frame(maxWidth: .infinity)
        }
      }
      .disabled(busy)
      .buttonStyle(.borderedProminent)
      .controlSize(.large)
      .frame(maxWidth: 500)
      .padding()
      .background(.regularMaterial)
    }
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: editing)
    .task { await synchronize(save: false) }
  }

  private func synchronize(save: Bool) async {
    defer { busy = false }
    do {
      if save { try await preference.save(offline) }
      saved = try await preference.read()
      offline = saved ?? true
      await gate.update(locked: true, offlineOnly: offline)
      failed = false
      editing = false
    } catch {
      await gate.update(locked: true, offlineOnly: true)
      failed = true
      saved = nil
      editing = false
      offline = true
    }
  }
}

private struct Benefit: View {
  let title: LocalizedStringKey
  let detail: LocalizedStringKey

  init(_ title: LocalizedStringKey, detail: LocalizedStringKey) {
    self.title = title
    self.detail = detail
  }

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemName: "checkmark.circle.fill")
        .foregroundStyle(.green).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.headline)
        Text(detail).font(.subheadline).foregroundStyle(.secondary)
      }
    }.accessibilityElement(children: .combine)
  }
}
