import OmniCore

import Testing

@Test func draftBoundsPreservePriorWork() {
  var shelf = DraftShelf()
  let accepted1 = shelf.add("   ", kind: .chat)
  #expect(!accepted1)
  let accepted2 = shelf.add(String(repeating: "é", count: DraftShelf.byteLimit), kind: .chat)
  #expect(!accepted2)
  for i in 0..<DraftShelf.capacity {
    let accepted3 = shelf.add("Draft \(i)", kind: .music)
    #expect(accepted3)
  }
  let accepted4 = shelf.add("Overflow", kind: .video)
  #expect(!accepted4)
  #expect(shelf.entries.last?.text == "Draft 0")
}
@Test func removalIsByIdentity() throws {
  var shelf = DraftShelf()
  for kind in DraftKind.allCases {
    let accepted5 = shelf.add("same", kind: kind)
    #expect(accepted5)
  }
  let entry = try #require(shelf.entries.first)
  shelf.remove(id: entry.id)
  #expect(!shelf.entries.contains { $0.id == entry.id })
  #expect(shelf.entries.count == DraftKind.allCases.count - 1)
}
@Test func localJSONValidation() throws {
  #expect(throws: (any Error).self) { try JSONTool.format("{") }
  #expect(throws: JSONTool.Failure.oversized) {
    try JSONTool.format(String(repeating: "0", count: DraftShelf.byteLimit + 1))
  }
  #expect(try JSONTool.format("true") == "true")
  #expect(try JSONTool.format(#"{"city":"São Paulo"}"#).contains("São Paulo"))
}
