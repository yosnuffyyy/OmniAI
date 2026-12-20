import Foundation
import Observation

enum VaultOperation: Sendable {
  case create(DraftShelf)
  case unlock, erase
}
enum VaultFailure: Error { case unavailable, authentication, storage }
protocol VaultStorage: Actor {
  func configured() throws -> Bool
  func perform(_ operation: VaultOperation) async throws -> DraftShelf
  func save(_ shelf: DraftShelf) throws
  func lock()
}

@MainActor @Observable
final class LibraryVault {
  private let store: any VaultStorage
  init(store: any VaultStorage) { self.store = store }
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

  @discardableResult
  func authenticate(_ operation: VaultOperation) -> Task<Void, Never>? {
    guard !busy else { return nil }
    busy = true
    let start = revision
    return Task {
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
        case VaultFailure.unavailable:
          message = "Set a device passcode in iPhone Settings, then try again."
        case VaultFailure.authentication:
          message = "Authentication didn’t finish. Try again when you’re ready."
        default:
          await store.lock()
          // A failed erase can leave no visible store while the previous UI still holds drafts.
          let configured = try? await store.configured()
          if enabled || configured != false {
            epoch = UUID()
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

  @discardableResult
  func change(_ update: (inout DraftShelf) -> Void, completed: @escaping @MainActor () -> Void = {})
    -> Task<Void, Never>?
  {
    guard !busy, !locked else { return nil }
    var next = shelf
    update(&next)
    if !enabled {
      shelf = next
      completed()
      return nil
    }
    let start = revision
    busy = true
    return Task {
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
