import SwiftUI

enum Ink {
  static let edge: CGFloat = 24
  static let corner: CGFloat = 20
  static let accent = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.53, green: 0.68, blue: 1, alpha: 1)
        : UIColor(red: 0.14, green: 0.31, blue: 0.80, alpha: 1)
    })
  static let canvas = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.034, green: 0.04, blue: 0.059, alpha: 1)
        : UIColor(red: 0.97, green: 0.975, blue: 0.993, alpha: 1)
    })
  static let detail = Color(
    uiColor: UIColor { traits in
      if traits.accessibilityContrast == .high { return UIColor.label.resolvedColor(with: traits) }
      return traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.70, green: 0.73, blue: 0.79, alpha: 1)
        : UIColor(red: 0.32, green: 0.35, blue: 0.41, alpha: 1)
    })
  static let surface = Color(uiColor: .secondarySystemGroupedBackground)
}

struct PrimaryAction: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.isEnabled) private var enabled
  @Environment(\.colorScheme) private var scheme

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .multilineTextAlignment(.center)
      .padding(.horizontal, 18).padding(.vertical, 15)
      .frame(maxWidth: .infinity, minHeight: 54)
      .foregroundStyle(scheme == .dark ? Color.black : .white)
      .background(Ink.accent, in: RoundedRectangle(cornerRadius: 17))
      .opacity(enabled ? (configuration.isPressed ? 0.82 : 1) : 0.55)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.977 : 1)
      .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: configuration.isPressed)
  }
}

/// A finite entrance keeps the mark still after the first reveal.
struct OrbitMark: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var open = false
  var size: CGFloat = 116

  var body: some View {
    ZStack {
      ForEach(0..<6) { index in
        Capsule()
          .stroke(
            LinearGradient(
              colors: [Ink.accent, .cyan, Ink.accent.opacity(0.45)],
              startPoint: .topLeading, endPoint: .bottomTrailing),
            lineWidth: size * 0.043
          )
          .frame(width: size * 0.32, height: size * 0.58)
          .offset(y: -size * 0.18)
          .rotationEffect(.degrees(Double(index) * (open || reduceMotion ? 60 : 32)))
      }
    }
    .frame(width: size, height: size)
    .background {
      RadialGradient(
        colors: [Ink.accent.opacity(0.19), .clear], center: .center,
        startRadius: 0, endRadius: size * 0.85
      )
      .frame(width: size * 1.7, height: size * 1.7)
    }
    .animation(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.14), value: open)
    .onAppear { open = true }
    .accessibilityHidden(true)
  }
}

struct Benefit: View {
  let title: String
  let detail: String
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 14) {
      Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(title).font(.headline)
        Text(detail).font(.subheadline).foregroundStyle(Ink.detail)
      }
    }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
  }
}

enum Appearance: String, CaseIterable {
  case system = "System"
  case light = "Light"
  case dark = "Dark"
  var scheme: ColorScheme? {
    switch self {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }
}

struct AppearancePicker: View {
  @AppStorage("appearance") private var choice = Appearance.system
  @Environment(\.dynamicTypeSize) private var typeSize
  var body: some View {
    let picker = Picker("Appearance", selection: $choice) {
      ForEach(Appearance.allCases, id: \.self) { style in Text(style.rawValue).tag(style) }
    }
    if typeSize.isAccessibilitySize {
      picker.pickerStyle(.menu)
    } else {
      picker.pickerStyle(.segmented)
    }
  }
}
