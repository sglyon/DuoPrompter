import Foundation

/// Works out where in the script the speaker is, one recognized word at a time.
/// Pure logic, so it's unit tested without a microphone.
struct ScriptMatcher {
    /// Normalized script words, one per whitespace-separated token (the same count `PrompterEngine` uses).
    /// Tokens that are only punctuation become "" and are skipped when lining words up.
    private let words: [String]
    private var recent: [String] = []
    private var unmatched = 0

    /// True after several recognized words in a row that aren't in the script nearby.
    var isOffScript: Bool { unmatched >= 4 }

    init(script: String) {
        words = script.split(whereSeparator: \.isWhitespace).map(Self.normalize)
    }

    static func normalize(_ s: some StringProtocol) -> String {
        String(String.UnicodeScalarView(s.lowercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains)))
    }

    /// Feed one recognized word. `cursor` is the index of the next script word expected.
    /// Returns the new cursor (just past the matched word), or nil if the word isn't in the script nearby.
    mutating func hear(_ word: String, cursor: Int) -> Int? {
        let w = Self.normalize(word)
        guard !w.isEmpty else { return nil }
        recent = Array((recent + [w]).suffix(3))
        if let p = locate(cursor: cursor) {
            unmatched = 0
            return p + 1
        }
        unmatched += 1
        return nil
    }

    mutating func reset() {
        recent = []
        unmatched = 0
    }

    private func locate(cursor: Int) -> Int? {
        let full = recent.count == 3
        // Forward first: normal reading, or a skipped line. Nearby, 2 of the last 3 words must line up;
        // further ahead all 3 must, so common phrases ("and the") don't cause jumps.
        let lo = max(cursor, 0), hi = min(cursor + (full ? 40 : 3), words.count)
        for p in lo..<max(lo, hi) {
            let need = full ? (p - cursor < 6 ? 2 : 3) : recent.count
            if score(endingAt: p) >= need { return p }
        }
        // Then back: re-reading a line. All 3 must line up.
        guard full, cursor > 0 else { return nil }
        for p in stride(from: min(cursor, words.count) - 1, through: max(cursor - 30, 0), by: -1)
        where score(endingAt: p) == 3 {
            return p
        }
        return nil
    }

    /// How many recent words line up with the script ending at `p`. The newest word must match.
    private func score(endingAt p: Int) -> Int {
        guard let newest = recent.last, Self.same(newest, words[p]) else { return 0 }
        var n = 1, i = p
        for spoken in recent.dropLast().reversed() {
            i -= 1
            while i >= 0, words[i].isEmpty { i -= 1 }
            guard i >= 0 else { break }
            if Self.same(spoken, words[i]) { n += 1 }
        }
        return n
    }

    /// Exact match, or a shared 4-letter stem on longer words (recognizer tense/plural slips).
    private static func same(_ a: String, _ b: String) -> Bool {
        a == b || (min(a.count, b.count) >= 5 && a.prefix(4) == b.prefix(4))
    }
}
