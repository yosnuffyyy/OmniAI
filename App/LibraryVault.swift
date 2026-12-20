import SwiftUI

struct VaultSettings: View {
  @Environment(LibraryVault.self) private var vault
  @State private var enable = false
  var body: some View {
    Section {
      if vault.enabled {
        Button("Lock now", systemImage: "lock") { vault.lock() }
        EraseLibrary()
      } else {
        Button("Enable encrypted Library", systemImage: "lock.shield") { enable = true }
          .accessibilityIdentifier("enableVault")
          .confirmationDialog(
            "Encrypt this Library and enable app lock?", isPresented: $enable,
            titleVisibility: .visible
          ) {
            Button("Cancel", role: .cancel) {}
            Button("Encrypt Library") { vault.authenticate(.create(vault.shelf)) }
          } message: {
            Text(
              "This saves all current Library drafts and future additions on this iPhone only. Removing the device passcode can make them unrecoverable. There is no backup or recovery key."
            )
          }
      }
    } header: {
      Text("App lock and storage")
    } footer: {
      Text(
        vault.enabled
          ? "Locked on launch and in the background. Unsaved editor text is discarded on lock. Face ID, Touch ID or the device passcode can unlock, including after biometric re-enrollment."
          : "Temporary mode. Enable storage to save Library drafts and require Face ID, Touch ID or your device passcode on return."
      )
    }.listRowBackground(Ink.surface)
  }
}

struct EraseLibrary: View {
  @Environment(LibraryVault.self) private var vault
  @State private var erase = false
  var body: some View {
    Button("Erase encrypted Library", role: .destructive) { erase = true }
      .confirmationDialog(
        "Delete all encrypted drafts, media and projects and disable app lock?",
        isPresented: $erase,
        titleVisibility: .visible
      ) {
        Button("Erase permanently", role: .destructive) { vault.authenticate(.erase) }
      } message: {
        Text(
          "Authentication is required. This deletes the encryption key and Library file. You cannot undo this."
        )
      }
  }
}

struct LockedView: View {
  @Environment(LibraryVault.self) private var vault
  var body: some View {
    ScrollView {
      VStack(spacing: 20) {
        Glyph(symbol: "lock.fill", size: 72)
        Text("OmniAI is locked").font(.largeTitle.bold())
        Text("Use Face ID, Touch ID or your device passcode to open your Library.").foregroundStyle(
          Ink.detail)
        Button("Unlock") { vault.authenticate(.unlock) }.buttonStyle(PrimaryAction())
        EraseLibrary()
      }.multilineTextAlignment(.center).padding(24).padding(.top, 60)
    }
  }
}
