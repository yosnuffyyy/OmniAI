/// Construct these values only from native app state. Never decode permissions from model output.
public enum ChatRoute: Sendable, Equatable {
  case local(installedAndCompatible: Bool)
  case cloud(CloudAccess)
}

public struct CloudAccess: Sendable, Equatable {
  /// Closed list of reviewed routes. The transport must map each case to one fixed origin.
  public enum Origin: Sendable { case regularAPI, tokenPlan }
  public enum Eligibility: Sendable { case unknown, restricted, authorized }
  public enum Cost: Sendable { case verifiedFree, userApproved, unconfirmed }

  let destination: Origin
  let credentialOrigin: Origin
  let eligibility: Eligibility
  let cost: Cost

  public init(destination: Origin, credentialOrigin: Origin, eligibility: Eligibility, cost: Cost) {
    self.destination = destination
    self.credentialOrigin = credentialOrigin
    self.eligibility = eligibility
    self.cost = cost
  }
}

public enum Denial: Error, Equatable {
  case locked, offlineOnly, unavailableModel, mismatchedCredential, restrictedPlan
  case unverifiedAccess, needsCostConsent, revoked
}

/// Serializes policy changes with admission to the transport. In-flight cancellation
/// and endpoint validation belong to the eventual network implementation.
public actor RequestGate {
  private final class Epoch: Sendable {}
  private var epoch = Epoch()
  private var locked = true
  private var offlineOnly = true

  public init() {}

  public func update(locked: Bool, offlineOnly: Bool) {
    self.locked = locked
    self.offlineOnly = offlineOnly
    revokePending()
  }

  /// Call on changes to the account, model, consent or permissions.
  public func revokePending() { epoch = Epoch() }

  private func check(_ route: ChatRoute) throws {
    guard !locked else { throw Denial.locked }
    switch route {
    case .local(let ready):
      guard ready else { throw Denial.unavailableModel }
    case .cloud(let access):
      guard !offlineOnly else { throw Denial.offlineOnly }
      guard access.destination == access.credentialOrigin else { throw Denial.mismatchedCredential }
      guard access.destination != .tokenPlan else { throw Denial.restrictedPlan }
      guard access.eligibility == .authorized else { throw Denial.unverifiedAccess }
      guard access.cost != .unconfirmed else { throw Denial.needsCostConsent }
    }
  }

  /// Preparation may wait for a resource slot, but must never fetch credentials
  /// or send traffic. Start must synchronously initiate the approved operation.
  public func dispatch(
    _ route: ChatRoute,
    prepare: @Sendable () async throws -> Void = {},
    start: @Sendable (ChatRoute) throws -> Void
  ) async throws {
    try check(route)
    let before = epoch
    try Task.checkCancellation()
    try await prepare()
    try Task.checkCancellation()
    guard before === epoch else { throw Denial.revoked }
    try check(route)
    try start(route)
  }
}
