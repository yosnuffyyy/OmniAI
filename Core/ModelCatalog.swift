import Foundation

enum ModelCatalog {
  private struct List: Decodable {
    struct Item: Decodable {
      let id: String?
      let name: String?
      let supportedGenerationMethods: [String]?
    }
    let data: [Item]?
    let models: [Item]?
  }

  static func valid(_ id: String) -> Bool {
    guard (1...180).contains(id.utf8.count), let first = id.utf8.first,
      !id.lowercased().hasPrefix("sk-"), !id.hasPrefix("AIza"),
      !id.contains("//"), !id.contains("..")
    else { return false }
    func alphanumeric(_ c: UInt8) -> Bool {
      (48...57).contains(c) || (65...90).contains(c) || (97...122).contains(c)
    }
    return alphanumeric(first)
      && id.utf8.allSatisfy { alphanumeric($0) || ".-_/:".utf8.contains($0) }
  }

  static func parse(_ bytes: Data, provider: Provider) throws -> [String] {
    guard bytes.count <= 4_194_304, let response = try? JSONDecoder().decode(List.self, from: bytes)
    else { throw ChatIssue.catalog }
    var result = Set<String>()
    for item in (response.data ?? response.models ?? []).prefix(4096) {
      var id: String
      if provider == .gemini {
        guard let name = item.name, name.hasPrefix("models/"),
          item.supportedGenerationMethods?.contains("generateContent") == true
        else { continue }
        id = String(name.dropFirst(7))
      } else {
        guard let name = item.id else { continue }
        id = name
      }
      if valid(id) { result.insert(id) }
    }
    guard !result.isEmpty else { throw ChatIssue.catalog }
    return result.sorted()
  }
}
