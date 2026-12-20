import Foundation

enum Provider: String, CaseIterable, Codable, Sendable {
  case qwen = "QwenCloud"
  case openAI = "OpenAI"
  case deepSeek = "DeepSeek"
  case gemini = "Google Gemini"
  case anthropic = "Anthropic"
  case openRouter = "OpenRouter"

  var host: String {
    switch self {
    case .qwen: "ap-southeast-1.maas.qwencloudapi.com"
    case .openAI: "api.openai.com"
    case .deepSeek: "api.deepseek.com"
    case .gemini: "generativelanguage.googleapis.com"
    case .anthropic: "api.anthropic.com"
    case .openRouter: "openrouter.ai"
    }
  }

  private var base: String {
    let path =
      switch self {
      case .qwen: "/compatible-mode/v1"
      case .gemini: "/v1beta/openai"
      case .openAI, .anthropic: "/v1"
      case .deepSeek: ""
      case .openRouter: "/api/v1"
      }
    return "https://" + host + path
  }

  var endpoint: String { base + "/chat/completions" }
  var catalog: String {
    switch self {
    case .gemini: "https://" + host + "/v1beta/models?pageSize=1000"
    case .openRouter: base + "/models/user"
    case .anthropic: base + "/models?limit=1000"
    default: base + "/models"
    }
  }

  var models: [String] {
    switch self {
    case .qwen: ["qwen3.7-plus", "qwen3.8-flash"]
    case .openAI: ["gpt-4.1-mini", "gpt-4.1"]
    case .deepSeek: ["deepseek-flash", "deepseek-v4-pro"]
    case .gemini: ["gemini-2.5-flash", "gemini-2.5-pro"]
    case .anthropic: ["claude-sonnet-4-6", "claude-haiku-4-5"]
    case .openRouter: ["openai/gpt-4.1-mini", "anthropic/claude-sonnet-4.6"]
    }
  }

  var instructions: String {
    switch self {
    case .qwen: "https://docs.qwencloud.com/api-reference/preparation/api-key"
    case .openAI: "https://platform.openai.com/api-keys"
    case .deepSeek: "https://platform.deepseek.com/api_keys"
    case .gemini: "https://aistudio.google.com/apikey"
    case .anthropic: "https://platform.claude.com/settings/keys"
    case .openRouter: "https://openrouter.ai/keys"
    }
  }

  func validate(_ key: String) throws {
    guard (8...512).contains(key.utf8.count), key.utf8.allSatisfy({ (33...126).contains($0) })
    else { throw ChatIssue.key }
    guard !key.lowercased().hasPrefix("sk-sp-") else { throw ChatIssue.plan }
  }
}

enum ChatIssue: String, Error {
  case catalog = "No model suggestions available. Enter a model ID manually or choose an example."
  case model =
    "Enter a model ID, not a URL or key. Use letters, numbers, dots, underscores, slashes, colons or hyphens."
  case key = "Check the API key and paste it again."
  case plan = "Token Plan keys cannot be used for general chat."
  case denied = "Access denied. Check your API key, region and model permissions."
  case quota = "Rate or spending limit reached. Check your account before retrying."
  case request = "Request rejected. Check your model access or shorten the conversation."
  case unavailable = "Provider unavailable. Try again later."
  case stream = "The stream ended unexpectedly. Any partial text is shown below."
  case storage = "Keychain unavailable. Unlock your device and try again."
  case transport =
    "Connection interrupted. Check your network. The provider may have received your request."
  case size = "Conversation limit reached. Start a new chat or shorten the message."
  case blocked = "Cloud access is blocked. Check Offline Only and unlock the app."

  static func check(_ status: Int) throws {
    switch status {
    case 200: return
    case 401, 403: throw Self.denied
    case 402, 429: throw Self.quota
    case 400...499: throw Self.request
    default: throw Self.unavailable
    }
  }
}

struct ChatMessage: Encodable, Sendable {
  enum Role: String, Encodable { case user, assistant }
  let role: Role
  let content: String
}

struct ChatPayload: Encodable, Sendable {
  let destination: Provider
  let model: String
  let messages: [ChatMessage]
  let stream = true
  let store: Bool?
  enum CodingKeys: String, CodingKey {
    case model, messages, stream, store
    case maxTokens = "max_tokens"
    case maxCompletionTokens = "max_completion_tokens"
  }
  let maxTokens: Int?
  let maxCompletionTokens: Int?

  init(provider: Provider, model: String, messages: [ChatMessage], verification: Bool = false)
    throws
  {
    guard ModelCatalog.valid(model) else { throw ChatIssue.model }
    destination = provider
    guard messages.last?.role == .user else {
      throw ChatIssue.request
    }
    guard messages.count <= 39, messages.reduce(0, { $0 + $1.content.utf8.count }) <= 65536 else {
      throw ChatIssue.size
    }
    self.model = model
    self.messages = messages
    let limit = verification ? 256 : 2048
    maxTokens = provider == .openAI ? nil : limit
    maxCompletionTokens = provider == .openAI ? limit : nil
    store = provider == .openAI ? false : nil
  }
}

/// Only text deltas enter the transcript. Never interpret provider output as commands.
struct ChatEvents {
  private struct Envelope: Decodable {
    struct Choice: Decodable {
      struct Delta: Decodable { let content: String? }
      let delta: Delta
      enum CodingKeys: String, CodingKey {
        case delta
        case finishReason = "finish_reason"
      }
      let finishReason: String?
    }
    let choices: [Choice]
  }

  private var line = Data()
  private var data = Data()
  private var count = 0
  private var receivedStop = false
  private var hasText = false
  private(set) var done = false

  mutating func feed(_ byte: UInt8) throws -> String? {
    count += 1
    guard count <= 2_097_152, !done else { throw ChatIssue.stream }
    if byte != 10 {
      guard line.count < 65536 else { throw ChatIssue.stream }
      line.append(byte)
      return nil
    }
    if line.last == 13 { line.removeLast() }
    defer { line.removeAll(keepingCapacity: true) }
    if !line.isEmpty {
      if line.starts(with: "data:".utf8) {
        guard data.count + line.count <= 65536 else { throw ChatIssue.stream }
        if !data.isEmpty { data.append(10) }
        data.append(contentsOf: line.dropFirst(5))
      }
      return nil
    }
    guard !data.isEmpty else { return nil }
    defer { data.removeAll(keepingCapacity: true) }
    if String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
      == "[DONE]"
    {
      guard receivedStop, hasText else { throw ChatIssue.stream }
      done = true
      return nil
    }
    guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else {
      throw ChatIssue.stream
    }
    guard let choice = envelope.choices.first else { return nil }
    guard !receivedStop else { throw ChatIssue.stream }
    if let reason = choice.finishReason {
      guard reason == "stop" else { throw ChatIssue.stream }
      receivedStop = true
    }
    guard let chunk = choice.delta.content, !chunk.isEmpty else { return nil }
    hasText = true
    return chunk
  }
}
