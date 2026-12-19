import Foundation
import Testing

// Read the asset files in the checkout. No UIKit dependency in the portable suite.
private struct ColorSet: Decodable {
  struct Variant: Decodable {
    struct Swatch: Decodable {
      let components: [String: String]
    }
    let color: Swatch
    let appearances: [[String: String]]?

    func luminance() throws -> Double {
      let components = color.components
      #expect(components["alpha"] == "1.000")
      func channel(_ key: String) throws -> Double {
        let field = try #require(components[key])
        let value = try #require(Int(field.dropFirst(2), radix: 16))
        let c = Double(value) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
      }
      return try 0.2126 * channel("red") + 0.7152 * channel("green") + 0.0722 * channel("blue")
    }
  }

  let colors: [Variant]

  static func load(_ name: String) throws -> [String: Double] {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("App/Assets.xcassets/\(name).colorset/Contents.json")
    let set = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
    var result: [String: Double] = [:]
    for variant in set.colors {
      let key = (variant.appearances ?? []).compactMap { $0["value"] }.sorted().joined(
        separator: "-")
      result[key] = try variant.luminance()
    }
    #expect(result.keys.sorted() == ["", "dark", "dark-high", "high"])
    return result
  }
}

@Test func semanticPaletteContrast() throws {
  for ink in ["Title", "Detail", "AccentColor", "Success", "Danger", "Outline", "OnAccent"] {
    let front = try ColorSet.load(ink)
    let surfaces =
      ink == "OnAccent" ? ["AccentColor"] : ["Canvas", "Surface", "Raised", "Selection"]
    let minimum = ink == "Outline" ? 3.0 : 4.5
    for surface in surfaces {
      let back = try ColorSet.load(surface)
      for (appearance, first) in front {
        let second = try #require(back[appearance])
        let contrast = (max(first, second) + 0.05) / (min(first, second) + 0.05)
        #expect(contrast >= minimum, "\(ink) on \(surface) in \(appearance)")
      }
    }
  }
}
