import SwiftUI

struct Studios<Destination: View>: View {
  let destination: (DraftKind) -> Destination
  @Environment(\.dynamicTypeSize) private var type

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("Write a creative brief. Generation needs a compatible model and isn’t available yet.")
          .foregroundStyle(Ink.detail).font(.subheadline)
        let layout =
          type >= .xxLarge
          ? AnyLayout(VStackLayout(spacing: 12))
          : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
          feature(.image)
          feature(.video)
        }
        Text("Audio").font(.title2.bold()).padding(.top, 8).accessibilityAddTraits(.isHeader)
        VStack(spacing: 0) {
          ForEach([DraftKind.speech, .effects, .music], id: \.self) { kind in
            NavigationLink {
              destination(kind)
            } label: {
              HStack(spacing: 12) {
                Glyph(symbol: kind.symbol)
                VStack(alignment: .leading, spacing: 3) {
                  Text(kind.rawValue).font(.headline)
                  Text(kind.brief).font(.subheadline).foregroundStyle(Ink.detail)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(
                  Ink.detail)
              }
              .padding(16).contentShape(Rectangle())
            }.accessibilityLabel(kind.rawValue).accessibilityHint(kind.brief)
            if kind != .music { Divider().padding(.leading, 72) }
          }
        }.panel()
      }
      .buttonStyle(.plain).multilineTextAlignment(.leading).foregroundStyle(Ink.title)
      .frame(maxWidth: 600).padding(Ink.edge).frame(maxWidth: .infinity)
    }.background(Ink.canvas)
  }

  private func feature(_ kind: DraftKind) -> some View {
    NavigationLink {
      destination(kind)
    } label: {
      VStack(alignment: .leading, spacing: 12) {
        StudioArtwork(kind: kind).frame(height: 108)
        HStack {
          Text(kind.rawValue).font(.headline)
          Spacer()
          Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Ink.detail)
        }.padding(.horizontal, 14).padding(.bottom, 14)
      }
      .panel().clipShape(RoundedRectangle(cornerRadius: Ink.corner))
    }.accessibilityLabel(kind.rawValue).accessibilityHint(kind.brief)
  }
}

/// Small vector illustrations for the two visual tools. No generated media.
struct StudioArtwork: View {
  let kind: DraftKind
  var body: some View {
    ZStack {
      LinearGradient(
        colors: kind == .image
          ? [Color(red: 0.35, green: 0.19, blue: 0.70), Color(red: 0.83, green: 0.67, blue: 1)]
          : [Color(red: 0.62, green: 0.43, blue: 0.96), Color(red: 0.19, green: 0.10, blue: 0.42)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
      if kind == .image {
        Circle().fill(Color(red: 1, green: 0.89, blue: 0.88)).frame(width: 34).offset(x: 24, y: -16)
        Ridge(peak: 0.73).fill(.white.opacity(0.39))
        Ridge(peak: 0.28).fill(Color(red: 0.31, green: 0.18, blue: 0.58))
        Ridge(peak: 0.87).fill(Color(red: 0.18, green: 0.11, blue: 0.36)).offset(y: 18)
      } else {
        ForEach(0..<5) { i in
          RoundedRectangle(cornerRadius: 13).stroke(
            .white.opacity(0.15 + Double(i) * 0.11), lineWidth: 1.5
          )
          .frame(width: 65, height: 47)
          .rotationEffect(.degrees(Double(i - 4) * 12))
          .offset(x: CGFloat(i - 4) * 9 + 12, y: CGFloat(i - 4) * 3 + 5)
        }
        Image(systemName: "play.fill").font(.title3).foregroundStyle(.white).offset(x: 13, y: 5)
      }
    }.clipped().accessibilityHidden(true)
  }
}

private struct Ridge: Shape {
  let peak: CGFloat
  func path(in rect: CGRect) -> Path {
    Path { path in
      path.move(to: CGPoint(x: 0, y: rect.height))
      path.addLine(to: CGPoint(x: 0, y: rect.height * 0.83))
      path.addLine(to: CGPoint(x: peak * rect.width, y: rect.height * 0.43))
      path.addLine(to: CGPoint(x: rect.width, y: rect.height * 0.78))
      path.addLine(to: CGPoint(x: rect.width, y: rect.height))
      path.closeSubpath()
    }
  }
}

extension DraftKind {
  var brief: String {
    switch self {
    case .chat: "Write a question"
    case .image: "Plan a composition"
    case .video: "Outline a sequence"
    case .speech: "Write a script"
    case .effects: "Describe a sound"
    case .music: "Shape a soundtrack"
    case .json: "Check and format"
    }
  }
  var starters: [String] {
    switch self {
    case .chat: ["Help me plan ", "Explain how ", "Compare "]
    case .image: ["Close-up of ", "Wide shot of ", "Portrait of "]
    case .video: ["The camera follows ", "Open on ", "Slow pan across "]
    case .speech: ["Welcome to ", "Imagine ", "Today’s story begins "]
    case .effects: ["A distant ", "A sudden ", "A continuous "]
    case .music: ["A slow piano ", "An upbeat ", "A cinematic "]
    case .json: []
    }
  }
}
