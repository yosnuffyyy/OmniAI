import SwiftUI

enum Ink {
  static let edge: CGFloat = 20
  static let corner: CGFloat = 18
  static let accent = Color("AccentColor")
  static let onAccent = Color("OnAccent")
  static let canvas = Color("Canvas")
  static let surface = Color("Surface")
  static let raised = Color("Raised")
  static let selection = Color("Selection")
  static let title = Color("Title")
  static let detail = Color("Detail")
  static let outline = Color("Outline")
  static let success = Color("Success")
  static let danger = Color("Danger")
  static let lightEdge = Color("LightEdge")
}

struct Feedback: DynamicProperty {
  @Environment(\.accessibilityReduceMotion) private var systemReduced
  @AppStorage("reduceEffects") private var reduceEffects = false
  @AppStorage("haptics") var haptics = true
  var reduced: Bool { systemReduced || reduceEffects }
  var press: Animation? { reduced ? nil : .snappy(duration: 0.16) }
  var selection: Animation? { reduced ? nil : .easeOut(duration: 0.18) }
  var step: Animation? { reduced ? nil : .snappy(duration: 0.3) }
}

extension View {
  func workspaceCanvas() -> some View {
    scrollContentBackground(.hidden).background(Ink.canvas)
  }

  func panel(selected: Bool = false, outlined: Bool = false, radius: CGFloat = Ink.corner)
    -> some View
  {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    return background(selected ? Ink.selection : Ink.surface, in: shape)
      .overlay {
        if outlined || selected {
          shape.strokeBorder(selected ? Ink.accent : Ink.outline, lineWidth: selected ? 2 : 1)
            .allowsHitTesting(false)
        }
      }
  }
}

struct PrimaryAction: ButtonStyle {
  var compact = false
  var effects = Feedback()
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(compact ? .subheadline.weight(.semibold) : .headline)
      .multilineTextAlignment(.center)
      .padding(.horizontal, compact ? 14 : 18).padding(.vertical, compact ? 10 : 14)
      .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 44 : 54)
      .foregroundStyle(enabled ? Ink.onAccent : Ink.detail)
      .background(enabled ? Ink.accent : Ink.raised, in: RoundedRectangle(cornerRadius: 16))
      .contentShape(Rectangle())
      .opacity(configuration.isPressed ? 0.84 : 1)
      .scaleEffect(configuration.isPressed && !effects.reduced ? 0.98 : 1)
      .animation(effects.press, value: configuration.isPressed)
  }
}

/// The three rings converge once, with the middle ribbon lit from below.
struct OrbitMark: View {
  var size: CGFloat = 116
  var animated = false
  var effects = Feedback()
  @Environment(\.accessibilityReduceTransparency) private var opaque
  @State private var open = false
  var body: some View {
    let spread = open || !animated || effects.reduced
    ZStack {
      ForEach(0..<3) { index in
        Ellipse()
          .stroke(
            LinearGradient(
              colors: index == 1
                ? [Ink.accent, Ink.accent, Ink.lightEdge]
                : [Ink.lightEdge, Ink.accent, Color(red: 0.36, green: 0.18, blue: 0.73)],
              startPoint: UnitPoint(x: 0.2, y: 0), endPoint: UnitPoint(x: 0.8, y: 1)),
            lineWidth: size * 0.084
          )
          .frame(width: size * 0.50, height: size * 0.82)
          .offset(x: CGFloat(index - 1) * size * (spread ? 0.176 : 0.045))
      }
    }
    .frame(width: size, height: size)
    .rotationEffect(.degrees(spread ? 32 : 14))
    .background {
      if !opaque {
        RadialGradient(
          colors: [Ink.accent.opacity(0.14), .clear], center: .center,
          startRadius: 0, endRadius: size * 0.88
        )
        .frame(width: size * 1.8, height: size * 1.8)
      }
    }
    .animation(effects.reduced ? nil : .spring(duration: 0.54, bounce: 0.1), value: open)
    .onAppear { open = true }
    .accessibilityHidden(true)
  }
}

struct Glyph: View {
  let symbol: String
  var size: CGFloat = 44
  var body: some View {
    Image(systemName: symbol)
      .font(.system(size: size * 0.46, weight: .medium))
      .symbolRenderingMode(.hierarchical).foregroundStyle(Ink.accent)
      .frame(width: size, height: size)
      .background(Ink.selection, in: RoundedRectangle(cornerRadius: size * 0.3))
      .accessibilityHidden(true)
  }
}

struct Benefit: View {
  let title: String
  let detail: String
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.success).accessibilityHidden(
        true)
      VStack(alignment: .leading, spacing: 4) {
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
