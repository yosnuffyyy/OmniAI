import OmniCore
import Testing

@Test func lateEventsCannotCrossTurns() {
  var first = ReplyBuffer(byteLimit: 128)
  var second = ReplyBuffer(byteLimit: 128)
  let old = first.token
  first.receive(.text("partial"), for: old)
  first.receive(.stop, for: old)
  for event in [ReplyBuffer.Event.text("late"), .finish, .failure] {
    first.receive(event, for: old)
    second.receive(event, for: old)
  }
  #expect(first.text == "partial")
  #expect(first.state == .stopped)
  second.receive(.text("new"), for: second.token)
  second.receive(.finish, for: second.token)
  second.receive(.stop, for: second.token)
  #expect(second.text == "new")
  #expect(second.state == .completed)
}

@Test func utf8LimitRejectsWholeChunk() {
  var reply = ReplyBuffer(byteLimit: 3)
  reply.receive(.text("é"), for: reply.token)
  reply.receive(.text("ab"), for: reply.token)
  reply.receive(.finish, for: reply.token)
  #expect(reply.text == "é")
  #expect(reply.state == .limitReached)
}

@Test func failureIsTerminal() {
  var reply = ReplyBuffer(byteLimit: 64)
  reply.receive(.failure, for: reply.token)
  reply.receive(.text("late"), for: reply.token)
  #expect(reply.text.isEmpty)
  #expect(reply.state == .failed)
}
