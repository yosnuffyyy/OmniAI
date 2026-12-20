import SwiftUI

/// A listening indicator, independent of the microphone's audio level.
struct VoiceBeacon: View {
  let symbol: String
  let listening: Bool
  private var effects = Feedback()
  @State private var shown = false

  var body: some View {
    ZStack {
      if listening && !effects.reduced {
        Circle().stroke(Ink.accent, lineWidth: 2)
          .phaseAnimator([false, true]) { ring, expanded in
            ring.scaleEffect(expanded ? 1.36 : 1).opacity(expanded ? 0 : 0.6)
          } animation: { _ in
            .easeOut(duration: 1.2)
          }
      }
      ForEach(0..<3) { index in
        Circle().stroke(Ink.accent.opacity(0.23 - Double(index) * 0.06), lineWidth: 1)
          .scaleEffect(shown || effects.reduced ? 1.12 + CGFloat(index) * 0.12 : 0.7)
      }
      Circle().fill(
        RadialGradient(
          colors: [
            Color(red: 0.78, green: 0.68, blue: 1), Color(red: 0.42, green: 0.21, blue: 0.85),
            Color(red: 0.19, green: 0.09, blue: 0.46),
          ], center: .topLeading, startRadius: 0, endRadius: 116)
      )
      .overlay(Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1.5))
      .shadow(color: Ink.accent.opacity(0.26), radius: 14, y: 6)
      Image(systemName: symbol).font(.system(size: 38, weight: .medium)).foregroundStyle(.white)
        .id(symbol).transition(.opacity)
    }
    .frame(width: 96, height: 96).padding(22)
    .scaleEffect(shown || effects.reduced ? 1 : 0.82)
    .animation(effects.step, value: shown)
    .animation(effects.selection, value: symbol)
    .onAppear { shown = true }.accessibilityHidden(true)
  }
}
