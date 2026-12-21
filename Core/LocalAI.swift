import Foundation
import Observation

enum LocalIssue: String, Error {
  case unavailable = "Model unavailable. Check the installation or device settings."
  case resources = "The device is warm or memory is low. Close other apps or try a smaller model."
  case invalid = "These files don’t match the supported model revision."
  case busy = "Finish the other local AI task first."
  case input = "This prompt exceeds the model’s limits."
  case failed = "Local generation stopped. No cloud request was made."
  case download = "Couldn’t download the model. Try again or import the listed files."
}

enum LocalModel: String, Codable, Sendable, CaseIterable, Identifiable {
  case apple = "Apple Intelligence"
  case story = "TinyStories 260K"
  case gguf = "SmolLM2 135M · GGUF"
  case mlx = "SmolLM2 135M · MLX"
  var compact: Bool { self == .gguf || self == .mlx }
  var id: Self { self }
  var hint: String {
    switch self {
    case .gguf, .mlx:
      "Short offline chat with recent turns. Up to 1,024 input bytes and 96 new tokens. Small models can be inaccurate."
    case .apple:
      "Ask a question. Each message is independent, up to 2,048 bytes and 512 reply tokens."
    case .story:
      "Start a story in English. Up to 96 printable ASCII characters and 64 new tokens. This model completes text and can repeat itself."
    }
  }
  func accepts(_ text: String) -> Bool {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
    switch self {
    case .gguf, .mlx: return text.utf8.count <= 1024 && !text.contains("<|")
    case .apple: return text.utf8.count <= 2048
    case .story: return text.utf8.count <= 96 && text.utf8.allSatisfy { (32...126).contains($0) }
    }
  }
}

@MainActor @Observable final class LocalWork {
  enum Purpose { case chat, code, voice }
  private var active: UUID?
  var busy: Bool { active != nil }
  func begin(_ model: LocalModel, _ purpose: Purpose, ready: Bool) throws -> UUID {
    guard ready, model == .apple || purpose == .chat else { throw LocalIssue.unavailable }
    guard !busy else { throw LocalIssue.busy }
    let token = UUID()
    active = token
    return token
  }
  func end(_ token: UUID) { if token == active { active = nil } }
}
enum ModelRange {
  static func accepts(offset: Int, total: Int, status: Int, range: String?, length: Int64) -> Bool {
    guard offset >= 0, offset < total, length == -1 || length == Int64(total - offset) else {
      return false
    }
    if status == 200 { return offset == 0 && range == nil }
    return status == 206 && range == "bytes \(offset)-\(total-1)/\(total)"
  }
}
