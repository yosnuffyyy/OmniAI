import SwiftUI

@MainActor @Observable
final class LibraryVault {
  private let store = VaultStore()
  private(set) var enabled = false
  private(set) var locked = false
  private(set) var busy = false
  private(set) var shelf = DraftShelf()
  var message: String?
  private(set) var epoch = UUID()
  private var revision = 0

  func restore() async throws {
    enabled = try await store.configured()
    locked = enabled
  }

  func lock() {
    guard enabled || busy else { return }
    revision += 1
    locked = true
    shelf = DraftShelf()
    message = nil
    Task { await store.lock() }
  }

  func authenticate(_ operation: VaultStore.Operation) {
    guard !busy else { return }
    busy = true
    let start = revision
    Task {
      defer { busy = false }
      do {
        guard start == revision else {
          try await restore()
          return
        }
        let result = try await store.perform(operation)
        guard revision == start else {
          await store.lock()
          try await restore()
          return
        }
        if case .erase = operation {
          enabled = false
          epoch = UUID()
        } else {
          enabled = true
        }
        shelf = result
        locked = false
      } catch {
        if revision != start {
          await store.lock()
          do { try await restore() } catch { locked = true }
          return
        }
        switch error {
        case VaultStore.Failure.unavailable:
          message = "Set a device passcode in iPhone Settings, then try again."
        case VaultStore.Failure.authentication:
          message = "Authentication didn’t finish. Try again when you’re ready."
        default:
          await store.lock()
          if (try? await store.configured()) != false {
            enabled = true
            locked = true
            shelf = DraftShelf()
          }
          message =
            "Couldn’t verify the Library or its key. Unlock your iPhone, check available storage and retry. Erasing the Library permanently deletes its contents."
        }
      }
    }
  }

  func change(_ update: (inout DraftShelf) -> Void, completed: @escaping @MainActor () -> Void = {})
  {
    guard !busy, !locked else { return }
    var next = shelf
    update(&next)
    if !enabled {
      shelf = next
      completed()
      return
    }
    let start = revision
    busy = true
    Task {
      defer { busy = false }
      do {
        try await store.save(next)
        guard start == revision else { return }
        shelf = next
        completed()
      } catch {
        if start == revision { message = "Change not saved. Check free space and try again." }
      }
    }
  }
}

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
        "Delete all encrypted drafts and disable app lock?", isPresented: $erase,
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
