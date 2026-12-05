import SwiftUI

/// Renders the script scrolled to `engine.progress`. The word at the current
/// progress sits on the reading line (a fraction of the view height from the top).
struct PrompterTextView: View {
    let text: String
    let engine: PrompterEngine
    var fontSize: CGFloat
    var mirrored: Bool
    var readingLine: CGFloat = 0.3   // 0 = top, 1 = bottom
    var showGuide: Bool = true

    @State private var contentHeight: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            let lineY = geo.size.height * readingLine
            ZStack(alignment: .topLeading) {
                Color.black

                ScriptText(text: text, spokenWords: engine.spokenWord)
                    .equatable()
                    .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineSpacing(fontSize * 0.25)
                    .multilineTextAlignment(.leading)
                    .frame(width: geo.size.width - 40, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = max($0, 1) }
                    .padding(.horizontal, 20)
                    .offset(y: lineY - fontSize * 0.6 - engine.progress * contentHeight)

                if showGuide {
                    // Fade above the reading line so the eye stays on the current line.
                    LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: max(lineY - fontSize * 0.8, 0))
                        .allowsHitTesting(false)
                    Image(systemName: "arrowtriangle.right.fill")
                        .font(.system(size: fontSize * 0.45))
                        .foregroundStyle(.red)
                        .offset(x: 2, y: lineY - fontSize * 0.25)
                }

                if engine.offScript {
                    Label("Off script — waiting for you", systemImage: "pause.circle.fill")
                        .font(.system(size: max(fontSize * 0.45, 14), weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.yellow, in: Capsule())
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }

                if let n = engine.countdown {
                    Text("\(n)")
                        .font(.system(size: min(geo.size.width, geo.size.height) * 0.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.black.opacity(0.6))
                }
            }
            .clipped()
            .scaleEffect(x: mirrored ? -1 : 1, y: 1)
        }
    }
}

/// The script, with words already said dimmed. Equatable so it only rebuilds when the spoken word changes,
/// not on every scroll frame.
private struct ScriptText: View, Equatable {
    let text: String
    let spokenWords: Int?

    var body: some View {
        var a = AttributedString(text)
        let tokens = text.split(whereSeparator: \.isWhitespace)
        if let spokenWords, spokenWords > 0, !tokens.isEmpty,
           let end = AttributedString.Index(tokens[min(spokenWords, tokens.count) - 1].endIndex, within: a) {
            a[a.startIndex..<end].foregroundColor = .white.opacity(0.35)
        }
        return Text(a)
    }
}
