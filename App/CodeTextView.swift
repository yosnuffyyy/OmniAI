import SwiftUI

struct CodeTextView: UIViewRepresentable {
  @Binding var text: String
  let path: String
  let editable: Bool
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeUIView(context: Context) -> UITextView {
    let view = UITextView()
    view.delegate = context.coordinator
    view.accessibilityLabel = "Source editor"
    view.backgroundColor = .clear
    view.autocapitalizationType = .none
    view.autocorrectionType = .no
    view.spellCheckingType = .no
    view.smartQuotesType = .no
    view.smartDashesType = .no
    view.smartInsertDeleteType = .no
    view.keyboardType = .asciiCapable
    view.adjustsFontForContentSizeCategory = true
    view.font = UIFontMetrics(forTextStyle: .callout).scaledFont(
      for: .monospacedSystemFont(ofSize: 15, weight: .regular))
    return view
  }
  func updateUIView(_ view: UITextView, context: Context) {
    let refresh = context.coordinator.parent.path != path
    context.coordinator.parent = self
    view.isEditable = editable
    guard view.markedTextRange == nil else { return }
    if !view.text.utf8.elementsEqual(text.utf8) {
      view.text = text
      context.coordinator.paint(view)
    } else if refresh {
      context.coordinator.paint(view)
    }
  }
  @MainActor final class Coordinator: NSObject, UITextViewDelegate {
    var parent: CodeTextView
    init(_ parent: CodeTextView) { self.parent = parent }
    func textViewDidChange(_ view: UITextView) {
      parent.text = view.text
      if view.markedTextRange == nil { paint(view) }
    }
    func paint(_ view: UITextView) {
      let storage = view.textStorage
      storage.beginEditing()
      storage.addAttribute(
        .foregroundColor, value: UIColor.label, range: NSRange(location: 0, length: storage.length))
      for span in CodeSyntax.spans(view.text, path: parent.path) {
        let color: UIColor
        switch span.style {
        case .comment: color = .secondaryLabel
        case .keyword: color = UIColor(Ink.accent)
        case .string: color = UIColor(Ink.success)
        case .number: color = .systemBlue
        }
        storage.addAttribute(.foregroundColor, value: color, range: span.range)
      }
      storage.endEditing()
    }
  }
}
