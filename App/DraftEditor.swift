import SwiftUI

struct DraftEditor: View {
  let kind: DraftKind
  @Binding var text: String
  @Environment(LibraryVault.self) private var vault
  private var shelf: DraftShelf { vault.shelf }
  @State private var savedID: UUID?
  @State private var error: String?
  @State private var formatted: String?
  @FocusState private var focused: Bool
  @Environment(\.dynamicTypeSize) private var type
  var effects = Feedback()

  private var capacityMessage: String? {
    if text.utf8.count > DraftShelf.byteLimit { return "Shorten this draft to 32 KB." }
    if shelf.entries.count >= DraftShelf.capacity {
      return "Library full. Remove a draft to add another."
    }
    return nil
  }

  var body: some View {
    GeometryReader { area in
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if kind == .json {
            codeHeader
          } else if !focused {
            if kind == .chat { Spacer(minLength: 0) }
            introduction
            if text.isEmpty { starters }
          }
          if kind == .chat && !focused { Spacer(minLength: 0) }
          composer
          if let studio = Studio(rawValue: kind.rawValue) {
            StudioControls(studio: studio, prompt: text)
          }
          if kind == .json { codeResult }
          footer
        }
        .frame(maxWidth: 580).padding(Ink.edge)
        .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .top)
      }
      .scrollDismissesKeyboard(.interactively)
    }
    .background(Ink.canvas)
    .onChange(of: text) { _, _ in
      formatted = nil
      error = nil
      if !text.isEmpty { savedID = nil }
    }
    .onChange(of: shelf.entries.count) { _, _ in
      if !shelf.entries.contains(where: { $0.id == savedID }) { savedID = nil }
    }
    .animation(effects.selection, value: savedID)
    .sensoryFeedback(.success, trigger: savedID) { _, id in id != nil && effects.haptics }
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button("Done") { focused = false }
      }
    }
  }

  private var introduction: some View {
    VStack(spacing: 12) {
      if kind == .chat {
        OrbitMark(size: 82)
        Text(kind.prompt).font(.title2.bold()).foregroundStyle(Ink.title)
        Label("Draft mode · No model connected", systemImage: "square.and.pencil").font(
          .subheadline
        )
        .foregroundStyle(Ink.accent).padding(.horizontal, 12).padding(.vertical, 7)
        .background(Ink.selection, in: Capsule())
      } else {
        if kind == .image || kind == .video {
          StudioArtwork(kind: kind).frame(height: 120).clipShape(
            RoundedRectangle(cornerRadius: Ink.corner))
        } else {
          Glyph(symbol: kind.symbol, size: 64)
        }
        Text(kind.prompt).font(.title3.weight(.semibold)).foregroundStyle(Ink.title)
        Text("Draft and customize below").font(.subheadline).foregroundStyle(Ink.detail)
      }
    }
    .frame(maxWidth: .infinity).multilineTextAlignment(.center)
  }

  private var starters: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 8) { phrases }.fixedSize(horizontal: true, vertical: false)
      VStack(spacing: 8) { phrases }
    }.frame(maxWidth: .infinity)
  }

  private var phrases: some View {
    ForEach(kind.starters, id: \.self) { phrase in
      Button {
        guard text.isEmpty else { return }
        text = phrase
        focused = true
      } label: {
        Text(phrase.trimmingCharacters(in: .whitespaces) + "…")
          .font(.subheadline.weight(.medium)).multilineTextAlignment(.center).padding(
            .horizontal, 12
          )
          .frame(minHeight: 44).background(Ink.selection, in: Capsule())
      }.accessibilityHint("Insert this phrase into your draft")
    }
  }

  private var codeHeader: some View {
    HStack(spacing: 12) {
      Glyph(symbol: "curlybraces")
      VStack(alignment: .leading, spacing: 2) {
        Text("JSON formatter").font(.headline).foregroundStyle(Ink.title)
        Text("Native tool · On this iPhone").font(.subheadline).foregroundStyle(Ink.detail)
      }
    }
  }

  private var composer: some View {
    VStack(alignment: .leading, spacing: 12) {
      TextField(kind == .json ? "JSON" : "Write a draft", text: $text, axis: .vertical)
        .lineLimit((kind == .json ? 6 : 3)...12).focused($focused)
        .autocorrectionDisabled().textInputAutocapitalization(.never)
        .font(kind == .json ? .system(.body, design: .monospaced) : .body)
        .foregroundStyle(Ink.title)
        .accessibilityIdentifier("draft")
      if kind == .json {
        Text("\(text.utf8.count) / \(DraftShelf.byteLimit) bytes")
          .font(.caption.monospacedDigit()).foregroundStyle(Ink.detail)
        Button("Check and format") { checkJSON() }.buttonStyle(PrimaryAction())
      } else {
        Divider()
        let layout =
          type.isAccessibilitySize
          ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
          : AnyLayout(HStackLayout(spacing: 8))
        layout {
          Label("Draft", systemImage: kind.symbol).font(.subheadline).foregroundStyle(Ink.detail)
          if !type.isAccessibilitySize { Spacer(minLength: 0) }
          saveButton.buttonStyle(PrimaryAction(compact: true))
        }
      }
    }
    .padding(16).panel(selected: focused, outlined: true, radius: 24)
    .animation(effects.selection, value: focused)
  }

  private var saveButton: some View {
    Button("Add to Library") {
      var updated = shelf
      if updated.add(text, kind: kind) {
        vault.change({ $0 = updated }) {
          focused = false
          text = ""
          savedID = shelf.entries.first?.id
        }
      }
    }
    .disabled(
      capacityMessage != nil || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
  }

  @ViewBuilder private var footer: some View {
    if let capacityMessage {
      Label(capacityMessage, systemImage: "exclamationmark.circle").foregroundStyle(Ink.danger)
    }
    if savedID != nil {
      Label("Added to Library", systemImage: "checkmark.circle.fill")
        .transition(.opacity)
        .font(.callout.bold()).foregroundStyle(Ink.success)
    }
    Text(
      vault.enabled
        ? "Library entries are encrypted on this iPhone. Locking clears the editor."
        : "Drafts stay in memory for this session only."
    )
    .font(.footnote).foregroundStyle(Ink.detail)
    .frame(maxWidth: .infinity, alignment: .center).multilineTextAlignment(.center)
  }

  private func checkJSON() {
    focused = false
    do {
      formatted = try JSONTool.format(text)
      error = nil
    } catch JSONTool.Failure.oversized {
      self.error = "The input or formatted output exceeds 32 KB. Try a smaller document."
    } catch {
      self.error = "Check the JSON syntax and the 32 KB size limit."
    }
  }

  @ViewBuilder private var codeResult: some View {
    if let error {
      Text(error).foregroundStyle(Ink.danger).font(.callout)
    }
    if let formatted {
      Label("Formatted preview", systemImage: "checkmark.circle").accessibilityIdentifier(
        "jsonPreview"
      )
      .font(.headline).foregroundStyle(Ink.success)
      Text("The original draft is unchanged. Parsing can normalize numbers and duplicate keys.")
        .font(.footnote).foregroundStyle(Ink.detail)
      ScrollView(.horizontal) {
        Text(verbatim: formatted).font(.system(.body, design: .monospaced)).textSelection(.enabled)
          .fixedSize(horizontal: true, vertical: true).padding()
      }.panel()
    }
    saveButton.buttonStyle(PrimaryAction(compact: true))
  }
}
