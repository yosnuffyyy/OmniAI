import SwiftUI

@main
struct OmniAIApp: App {
  private let preference = PrivacyPreference()
  private let gate = RequestGate()

  var body: some Scene {
    WindowGroup {
      GetStartedView(preference: preference, gate: gate)
    }
  }
}
