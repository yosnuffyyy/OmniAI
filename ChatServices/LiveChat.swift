import Foundation
import Observation

@MainActor protocol ChatPolicy: AnyObject, Sendable {
  var canUseCloud: Bool { get }
  func authorizeChat() async throws
}

@MainActor @Observable
final class LiveChat {
  struct Turn: Identifiable {
    let id = UUID()
    let question: String
    var answer = ReplyBuffer(byteLimit: 65536)
    var label: String {
      switch answer.state {
      case .completed: "Assistant"
      case .streaming: "Responding"
      case .stopped: "Stopped"
      case .limitReached: "Reply limit reached"
      case .failed: "Incomplete"
      }
    }
  }

  private let keys: ProviderKeys
  private let transport: any ChatTransport
  @ObservationIgnored private var secret: String?
  private(set) var operation: Task<Void, Never>?
  private var generation = UUID()
  private(set) var provider: Provider?
  private(set) var model = ""
  private(set) var threadID = UUID()
  private(set) var savedID: UUID?
  private(set) var turns: [Turn] = []
  private(set) var verifying = false
  private(set) var discovering = false
  var notice: String?
  var busy: Bool { operation != nil }
  var snapshot: SavedChat? {
    guard let provider, !turns.isEmpty else { return nil }
    return SavedChat(
      provider: provider, model: model,
      exchanges: turns.map {
        SavedChat.Exchange(question: $0.question, answer: $0.answer.text, state: $0.answer.state)
      })
  }

  func recorded(_ id: UUID, thread: UUID) {
    if thread == threadID { savedID = id }
  }

  func resume(_ item: Draft) -> Bool {
    guard !busy, let history = item.conversation, history.valid, history.provider == provider,
      history.model == model, secret != nil
    else { return false }
    clear()
    turns = history.exchanges.map { exchange in
      var turn = Turn(question: exchange.question)
      let token = turn.answer.token
      turn.answer.receive(.text(exchange.answer), for: token)
      switch exchange.state {
      case .completed: turn.answer.receive(.finish, for: token)
      case .failed, .limitReached: turn.answer.receive(.failure, for: token)
      case .streaming, .stopped: turn.answer.receive(.stop, for: token)
      }
      return turn
    }
    savedID = item.id
    return true
  }

  init(transport: any ChatTransport = CompatibleTransport(), keys: ProviderKeys = ProviderKeys()) {
    self.transport = transport
    self.keys = keys
  }

  func stop() {
    generation = UUID()
    operation?.cancel()
    operation = nil
    verifying = false
    discovering = false
    if let i = turns.indices.last, turns[i].answer.state == .streaming {
      let token = turns[i].answer.token
      turns[i].answer.receive(.stop, for: token)
    }
  }

  func clear() {
    stop()
    turns = []
    threadID = UUID()
    savedID = nil
    notice = nil
  }

  func disconnect() {
    clear()
    secret = nil
    provider = nil
    model = ""
  }

  func remove(_ target: Provider) {
    guard !busy else { return }
    if target == provider { disconnect() }
    let id = generation
    operation = Task {
      defer { if id == generation { operation = nil } }
      do {
        try await keys.remove(target)
        if id == generation { notice = "No saved key for \(target.rawValue)." }
      } catch { if id == generation { notice = ChatIssue.storage.rawValue } }
    }
  }

  private func ensure(_ id: UUID, _ session: any ChatPolicy) throws {
    try Task.checkCancellation()
    guard id == generation, session.canUseCloud else { throw ChatIssue.blocked }
  }

  func discover(
    _ target: Provider, supplied: String?, session: any ChatPolicy,
    deliver: @escaping @MainActor ([String]) -> Void
  ) {
    guard !busy, session.canUseCloud else { return }
    let id = generation
    discovering = true
    notice = nil
    operation = Task {
      defer {
        if generation == id {
          operation = nil
          discovering = false
        }
      }
      do {
        try await session.authorizeChat()
        try ensure(id, session)
        let key: String
        if let supplied { key = supplied } else { key = try await keys.read(target) }
        try ensure(id, session)
        let items = try await CompatibleTransport.discover(target, key: key)
        try ensure(id, session)
        guard !items.isEmpty else { throw ChatIssue.catalog }
        deliver(items)
      } catch {
        if generation == id { notice = (error as? ChatIssue ?? .transport).rawValue }
      }
    }
  }

  // Called only from a per-request confirmation. API key input never enters the transcript.
  func connect(
    _ target: Provider, model name: String, supplied: String?, remember: Bool,
    session: any ChatPolicy
  ) {
    guard !busy, session.canUseCloud else { return }
    notice = nil
    verifying = true
    let id = generation
    operation = Task {
      defer {
        if id == generation {
          operation = nil
          verifying = false
        }
      }
      do {
        let payload = try ChatPayload(
          provider: target, model: name,
          messages: [ChatMessage(role: .user, content: "Reply with OK.")], verification: true)
        try await session.authorizeChat()
        try ensure(id, session)
        let key: String
        if let supplied { key = supplied } else { key = try await keys.read(target) }
        try target.validate(key)
        try ensure(id, session)
        try await transport.stream(payload, provider: target, key: key) { _ in
          try Task.checkCancellation()
        }
        try ensure(id, session)
        if remember && supplied != nil { try await keys.save(key, for: target) }
        try ensure(id, session)
        turns = []
        threadID = UUID()
        savedID = nil
        provider = target
        model = name
        secret = key
        notice = "Verified \(name) on \(target.rawValue)."
      } catch { if id == generation { notice = (error as? ChatIssue ?? .transport).rawValue } }
    }
  }

  func send(_ question: String, session: any ChatPolicy) -> Bool {
    guard !busy, let provider, let secret, session.canUseCloud,
      !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { return false }
    let prior = turns.filter { $0.answer.state == .completed }.flatMap {
      [
        ChatMessage(role: .user, content: $0.question),
        ChatMessage(role: .assistant, content: $0.answer.text),
      ]
    }
    let payload: ChatPayload
    do {
      payload = try ChatPayload(
        provider: provider, model: model,
        messages: prior + [ChatMessage(role: .user, content: question)])
    } catch {
      notice = ChatIssue.size.rawValue
      return false
    }
    guard turns.count < 20 else {
      notice = ChatIssue.size.rawValue
      return false
    }
    notice = nil
    let id = UUID()
    generation = id
    let turn = Turn(question: question)
    turns.append(turn)
    let token = turn.answer.token
    operation = Task {
      defer { if generation == id { operation = nil } }
      do {
        try await session.authorizeChat()
        try ensure(id, session)
        try await transport.stream(payload, provider: provider, key: secret) { [weak self] chunk in
          try await self?.accept(chunk, for: token, id: id, session: session)
        }
        try ensure(id, session)
        if let i = turns.indices.last { turns[i].answer.receive(.finish, for: token) }
      } catch {
        guard generation == id, let i = turns.indices.last else { return }
        turns[i].answer.receive(.failure, for: token)
        notice = (error as? ChatIssue ?? .transport).rawValue
      }
    }
    return true
  }

  private func accept(
    _ text: String, for token: ReplyBuffer.Token, id: UUID, session: any ChatPolicy
  )
    throws
  {
    try ensure(id, session)
    guard let i = turns.indices.last else { throw CancellationError() }
    turns[i].answer.receive(.text(text), for: token)
    if turns[i].answer.state == .limitReached { throw ChatIssue.stream }
  }
}
