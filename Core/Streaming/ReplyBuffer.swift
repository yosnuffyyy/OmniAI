/// Own one buffer per response. The session routes events by token identity,
/// keeping stopped replies readable without accepting stale events.
public struct ReplyBuffer: Sendable {
  public final class Token: Sendable {
    fileprivate init() {}
  }

  public enum State: String, Codable, Sendable {
    case streaming, stopped, completed, failed, limitReached
  }

  public enum Event: Sendable {
    case text(String)
    case stop, finish, failure
  }

  public let token = Token()
  public private(set) var text = ""
  public private(set) var state = State.streaming
  private var remaining: Int

  public init(byteLimit: Int) {
    remaining = max(0, byteLimit)
  }

  /// A terminal state tells the caller to close the upstream task.
  public mutating func receive(_ event: Event, for source: Token) {
    guard source === token, state == .streaming else { return }
    switch event {
    case .text(let chunk):
      let count = chunk.utf8.count
      guard count <= remaining else {
        state = .limitReached
        return
      }
      remaining -= count
      text.append(chunk)
    case .stop: state = .stopped
    case .finish: state = .completed
    case .failure: state = .failed
    }
  }
}
