import Testing

@testable import OmniCore

private func cloud(
  _ origin: CloudAccess.Origin = .regularAPI,
  key: CloudAccess.Origin = .regularAPI,
  eligibility: CloudAccess.Eligibility = .authorized,
  cost: CloudAccess.Cost = .userApproved
) -> ChatRoute {
  .cloud(
    CloudAccess(destination: origin, credentialOrigin: key, eligibility: eligibility, cost: cost))
}

private func denied(_ gate: RequestGate, _ route: ChatRoute, _ reason: Denial) async {
  await #expect(throws: reason) {
    try await gate.dispatch(
      route, prepare: { Issue.record("Prepared a denied action") },
      start: { _ in
        Issue.record("Started a denied action")
      })
  }
}

@Test func defaultsDenyAccess() async {
  let gate = RequestGate()
  await denied(gate, cloud(), .locked)
  await denied(gate, .local(installedAndCompatible: true), .locked)
  await gate.update(locked: false, offlineOnly: true)
  await denied(gate, cloud(), .offlineOnly)
  await denied(gate, .local(installedAndCompatible: false), .unavailableModel)
}

@Test func cloudRestrictions() async {
  let gate = RequestGate()
  await gate.update(locked: false, offlineOnly: false)
  await denied(gate, cloud(key: .tokenPlan), .mismatchedCredential)
  await denied(gate, cloud(.tokenPlan, key: .tokenPlan), .restrictedPlan)
  await denied(gate, cloud(eligibility: .unknown), .unverifiedAccess)
  await denied(gate, cloud(eligibility: .restricted), .unverifiedAccess)
  await denied(gate, cloud(cost: .unconfirmed), .needsCostConsent)
}

@Test func approvedRoutesStartExactlyOnce() async throws {
  let gate = RequestGate()
  for route in [ChatRoute.local(installedAndCompatible: true), cloud(), cloud(cost: .verifiedFree)]
  {
    await gate.update(locked: false, offlineOnly: route == .local(installedAndCompatible: true))
    try await confirmation("Start selected route") { started in
      try await gate.dispatch(route) { selected in
        #expect(selected == route)
        started()
      }
    }
  }
}

@Test func transientRevocationInvalidatesPendingWork() async {
  let gate = RequestGate()
  await gate.update(locked: false, offlineOnly: false)
  await #expect(throws: Denial.revoked) {
    try await gate.dispatch(
      cloud(),
      prepare: {
        await gate.update(locked: true, offlineOnly: true)
        await gate.update(locked: false, offlineOnly: false)
      }, start: { _ in Issue.record("Stale authorization reused") })
  }
}

@Test func cancellationDuringPreparation() async {
  let gate = RequestGate()
  await gate.update(locked: false, offlineOnly: false)
  let task = Task {
    try await gate.dispatch(
      cloud(),
      prepare: {
        withUnsafeCurrentTask { $0?.cancel() }
      }, start: { _ in Issue.record("Started canceled work") })
  }
  await #expect(throws: CancellationError.self) { try await task.value }
}
