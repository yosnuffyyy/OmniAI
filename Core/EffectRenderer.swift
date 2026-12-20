import Foundation

enum EffectRenderer {
  static func render(_ effect: String, seconds: Int) throws -> Data {
    guard Studio.effects.options.contains(effect), (1...8).contains(seconds) else {
      throw MediaError.invalid
    }
    let count = 24_000 * seconds
    var wave = Data("RIFF".utf8)
    func append<T: FixedWidthInteger>(_ value: T) {
      withUnsafeBytes(of: value.littleEndian) { wave.append(contentsOf: $0) }
    }
    append(UInt32(36 + count * 2))
    wave.append(contentsOf: "WAVEfmt ".utf8)
    append(UInt32(16))
    append(UInt16(1))
    append(UInt16(1))
    append(UInt32(24_000))
    append(UInt32(48_000))
    append(UInt16(2))
    append(UInt16(16))
    wave.append(contentsOf: "data".utf8)
    append(UInt32(count * 2))
    var wind = 0.0
    for i in 0..<count {
      if i % 1024 == 0 { try Task.checkCancellation() }
      let t = Double(i) / 24_000
      let u = Double(i) / Double(count)
      let angle = 2 * Double.pi * t
      let signal: Double
      switch effect {
      case "Chime": signal = (sin(angle * 660) + 0.4 * sin(angle * 990)) * exp(-5 * u)
      case "Sweep": signal = sin(angle * (130 + 700 * u))
      case "Pulse": signal = sin(angle * 110) * pow(sin(angle * 2), 4)
      default:
        wind = 0.9 * wind + Double.random(in: -0.1...0.1)
        signal = wind * (1.5 + sin(angle * 0.7))
      }
      let envelope = min(1, min(t, Double(seconds) - t) * 40)
      append(Int16(clamping: Int(signal * envelope * 18000)))
    }
    return wave
  }
}
