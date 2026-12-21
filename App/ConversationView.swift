import SwiftUI

struct ConversationView: View {
  let session: Session
  @State private var input = ""
  @State private var confirm = false
  @State private var reset = false
  @State private var saved = false
  @FocusState private var focused: Bool
  private var chat: LiveChat { session.chat }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        VStack(alignment: .leading, spacing: 3) {
          if chat.local != nil {
            Label("On device", systemImage: "iphone").font(.headline).foregroundStyle(Ink.success)
          } else {
            Text(chat.provider?.rawValue ?? "").font(.headline)
          }
          Text(chat.model).font(.caption.monospaced()).foregroundStyle(Ink.detail)
        }
        Spacer()
        Menu {
          if chat.local == nil {
            Button(
              chat.savedID == nil ? "Save chat to Library" : "Update saved chat",
              systemImage: "books.vertical"
            ) { save() }
            .disabled(chat.busy || chat.turns.isEmpty)
          }
          Button("New chat", systemImage: "square.and.pencil") { reset = true }
          Button("Disconnect and clear chat", role: .destructive) { chat.disconnect() }
        } label: {
          Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
        }
        .accessibilityLabel("Conversation options")
      }.padding(.horizontal, Ink.edge)
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 20) {
            if chat.turns.isEmpty {
              OrbitMark(size: 76).frame(maxWidth: .infinity).padding(.top, 32)
              Text(chat.local == .story ? "Continue a story" : "Start a conversation").font(
                .title2.bold()
              ).frame(maxWidth: .infinity)
              Text(
                chat.local.map { $0.hint + " Local turns are temporary." }
                  ?? "Save or update from the options menu before leaving. New turns stay temporary until you save."
              )
              .foregroundStyle(Ink.detail).multilineTextAlignment(.center).frame(
                maxWidth: .infinity)
            }
            ForEach(chat.turns) { turn in
              VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: turn.question).textSelection(.enabled).padding(14)
                  .background(Ink.selection, in: RoundedRectangle(cornerRadius: 18))
                  .frame(maxWidth: .infinity, alignment: .trailing)
                Label(turn.label, systemImage: "sparkle").font(.subheadline.bold()).foregroundStyle(
                  Ink.accent)
                Text(verbatim: turn.answer.text).textSelection(.enabled).fixedSize(
                  horizontal: false, vertical: true)
              }.id(turn.id)
            }
            if let notice = chat.notice { Text(notice).font(.callout).foregroundStyle(Ink.detail) }
            if saved {
              Label(
                session.vault.enabled
                  ? "Saved to encrypted Library" : "Saved for this session only",
                systemImage: "checkmark.circle"
              ).foregroundStyle(
                Ink.success)
            }
            Color.clear.frame(height: 1).id("end")
          }.padding(Ink.edge)
        }.scrollDismissesKeyboard(.interactively)
          .onChange(of: chat.turns.count) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
          .overlay(alignment: .bottomTrailing) {
            if !chat.turns.isEmpty {
              Button("Latest", systemImage: "arrow.down") { proxy.scrollTo("end", anchor: .bottom) }
                .labelStyle(.iconOnly).buttonStyle(.bordered).padding(8)
            }
          }
      }
      HStack(alignment: .bottom) {
        TextField(
          chat.local == .story ? "Once upon a time" : "Message", text: $input, axis: .vertical
        ).lineLimit(1...5).focused($focused)
          .padding(12).panel(outlined: true)
        if chat.busy {
          Button("Stop", systemImage: "stop.fill") { chat.stop() }.buttonStyle(.bordered)
        } else {
          Button("Send", systemImage: "arrow.up.circle.fill") {
            focused = false
            if chat.local != nil {
              if chat.sendLocal(input, session: session) { input = "" }
            } else {
              confirm = true
            }
          }
          .labelStyle(.iconOnly).font(.largeTitle).frame(minWidth: 44, minHeight: 44)
          .disabled(
            !(chat.local == nil ? session.canUseCloud : session.canUseLocal)
              || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }.padding(12)
    }.background(Ink.canvas)
      .confirmationDialog(
        "Send to \(chat.model)?", isPresented: $confirm, titleVisibility: .visible
      ) {
        Button("Send message") {
          if chat.send(input, session: session) {
            input = ""
            saved = false
          }
        }
      } message: {
        Text(
          "\(chat.provider?.host ?? "") receives this message and completed turns. The provider can retain them and charge your account. Requested output limit is 2,048 tokens."
        )
      }
      .confirmationDialog(
        "Clear the current conversation?", isPresented: $reset, titleVisibility: .visible
      ) {
        Button("Start new chat", role: .destructive) {
          chat.clear()
          input = ""
          saved = false
        }
      }
  }

  private func save() {
    var next = session.vault.shelf
    let thread = chat.threadID
    let existing = next.entries.first(where: { $0.id == chat.savedID })?.id
    guard let snapshot = chat.snapshot, let id = next.saveChat(snapshot, replacing: existing) else {
      chat.notice = "Check Library capacity and the 32 KB transcript limit."
      return
    }
    session.vault.change(
      { $0 = next },
      completed: {
        chat.recorded(id, thread: thread)
        saved = true
      })
  }
}
