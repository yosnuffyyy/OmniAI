import SwiftUI

#if DEBUG
  #Preview("Violet components") {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        OrbitMark(size: 80).frame(maxWidth: .infinity)
        TrustStrip()
        OfflineControl(offline: .constant(true))
        Button("Get Started") {}.buttonStyle(PrimaryAction())
        Button("Save preferences") {}.buttonStyle(PrimaryAction()).disabled(true)
        ProgressView("Saving")
        Benefit(title: "Saved", detail: "Preference verified in Keychain.")
        Label("Check your JSON syntax.", systemImage: "exclamationmark.circle")
          .foregroundStyle(Ink.danger)
        StudioArtwork(kind: .image).frame(height: 120)
        StudioArtwork(kind: .video).frame(height: 120)
      }.padding(Ink.edge)
    }.background(Ink.canvas).tint(Ink.accent)
  }

  #Preview("Accessible Welcome") {
    WelcomeView(begin: {}, explore: {})
      .environment(\.dynamicTypeSize, .accessibility3)
      .preferredColorScheme(.dark).tint(Ink.accent)
  }
#endif
