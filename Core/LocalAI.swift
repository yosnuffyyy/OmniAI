import Foundation
import Observation

enum LocalIssue: String, Error {
  case unavailable = "Model unavailable. Check the installation or device settings."
  case invalid = "These files don’t match the supported model revision."
  case busy = "Finish the other local AI task first."
  case input = "This prompt exceeds the model’s limits."
  case failed = "Local generation stopped. No cloud request was made."
  case download = "Couldn’t download the model. Try again or import the two files."
}

enum LocalModel: String, Sendable, CaseIterable, Identifiable {
  case apple = "Apple Intelligence"
  case story = "TinyStories 260K"
  var id: Self { self }
  var hint: String {
    switch self {
    case .apple:
      "Ask a question. Each message is independent, up to 2,048 bytes and 512 reply tokens."
    case .story:
      "Start a story in English. Up to 96 printable ASCII characters and 64 new tokens. This model completes text and can repeat itself."
    }
  }
  func accepts(_ text: String) -> Bool {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
    switch self {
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
