import Foundation

enum CodeSyntax {
  enum Style: Int {
    case comment = 1
    case string, keyword, number
  }
  struct Span {
    let range: NSRange
    let style: Style
  }
  static func spans(_ text: String, path: String) -> [Span] {
    let ext = (path as NSString).pathExtension.lowercased()
    guard CodeProject.types.contains(ext), ext != "txt", text.utf8.count <= DraftShelf.byteLimit
    else { return [] }
    let comments =
      ["py", "yaml", "yml", "md"].contains(ext) ? "#[^\\n]*" : #"//[^\n]*|/\*[\s\S]*?\*/"#
    let tokens =
      #"("(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*')|\b(let|var|func|class|struct|private|public|import|export|if|else|for|return|in|switch|case|enum|async|await|guard|throws|try|throw|true|false|null|nil|const|function|def|from|while|break|continue|static|type|interface|fn|impl|package|self|mutating|some|view|void|int|String|Int|Double|Bool|True|False|None)\b|\b([0-9]+(?:\.[0-9]+)?)\b"#
    guard let regex = try? NSRegularExpression(pattern: "(" + comments + ")|" + tokens) else {
      return []
    }
    return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
      match in
      for i in 1..<match.numberOfRanges where match.range(at: i).location != NSNotFound {
        if let style = Style(rawValue: i) { return Span(range: match.range, style: style) }
      }
      return nil
    }
  }
}
