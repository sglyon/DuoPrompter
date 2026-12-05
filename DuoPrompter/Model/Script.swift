import Foundation
import Observation

struct Script: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var body: String
    var updatedAt = Date()

    var wordCount: Int {
        body.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    /// Estimated read time at a given words-per-minute.
    func duration(atWPM wpm: Double) -> TimeInterval {
        guard wpm > 0 else { return 0 }
        return Double(wordCount) / wpm * 60
    }
}

/// Scripts persisted as a single JSON file in Documents. Simple and easy to back up.
@Observable
final class ScriptStore {
    private(set) var scripts: [Script] = []

    private let url: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("scripts.json")
    }()

    init() {
        load()
        if scripts.isEmpty {
            scripts = [Script(title: "Welcome", body: Script.sampleBody)]
            save()
        }
    }

    func upsert(_ script: Script) {
        var s = script
        s.updatedAt = Date()
        if let i = scripts.firstIndex(where: { $0.id == s.id }) {
            scripts[i] = s
        } else {
            scripts.insert(s, at: 0)
        }
        scripts.sort { $0.updatedAt > $1.updatedAt }
        save()
    }

    func delete(at offsets: IndexSet) {
        for i in offsets.sorted(by: >) { scripts.remove(at: i) }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Script].self, from: data) else { return }
        scripts = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(scripts) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

extension Script {
    static let sampleBody = """
    Hi, welcome to the channel.

    This is your script. Edit it, or paste in your own.

    Open the phone flat, point the rear cameras at yourself, and read from the outer screen. \
    The text scrolls at the pace you set in words per minute.

    Press a volume button to pause or resume. A Bluetooth keyboard or page-turner remote works too: \
    space pauses, the up and down arrows change speed, left and right jump back or forward.

    Thanks for watching.
    """
}
