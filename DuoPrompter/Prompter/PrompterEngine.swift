import Foundation
import Observation
import QuartzCore

/// Drives scrolling. Position is stored as *progress* (0...1 through the script),
/// not points, so the inner and outer displays — which have different widths and
/// therefore different line wrapping — stay on the same words.
@Observable
final class PrompterEngine {
    var progress: Double = 0
    private(set) var isRunning = false
    var countdown: Int? = nil

    /// Words per minute. Typical on-camera delivery is ~130–170.
    var wpm: Double = 150
    var totalWords: Int = 1

    /// Voice-follow mode: index of the next word you'll say. nil = fixed-pace scrolling at `wpm`.
    var spokenWord: Int?
    /// Voice-follow mode: recent words aren't in the script, so scrolling holds still.
    var offScript = false

    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var countdownTimer: Timer?

    func load(_ script: Script) {
        stop()
        totalWords = max(script.wordCount, 1)
        progress = 0
        if spokenWord != nil { spokenWord = 0 }
        offScript = false
    }

    func start() {
        guard !isRunning else { return }
        if progress >= 1 {
            progress = 0
            if spokenWord != nil { spokenWord = 0 }
        }
        isRunning = true
        lastTimestamp = nil
        let link = CADisplayLink(target: DisplayLinkProxy(self), selector: #selector(DisplayLinkProxy.tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func pause() {
        isRunning = false
        link?.invalidate()
        link = nil
    }

    func toggle() { isRunning ? pause() : start() }

    func stop() {
        pause()
        cancelCountdown()
    }

    func reset() {
        stop()
        progress = 0
        if spokenWord != nil { spokenWord = 0 }
        offScript = false
    }

    /// Jump by a number of words (negative = back).
    func jump(words: Int) {
        if let w = spokenWord { spokenWord = min(max(w + words, 0), totalWords) }
        progress = min(max(progress + Double(words) / Double(totalWords), 0), 1)
    }

    func nudgeSpeed(_ delta: Double) {
        wpm = min(max(wpm + delta, 40), 400)
    }

    func runCountdown(from seconds: Int, then action: @escaping () -> Void) {
        cancelCountdown()
        guard seconds > 0 else { action(); return }
        countdown = seconds
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let next = (self.countdown ?? 1) - 1
            if next <= 0 {
                t.invalidate()
                self.countdown = nil
                action()
            } else {
                self.countdown = next
            }
        }
    }

    func cancelCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        countdown = nil
    }

    fileprivate func step(_ timestamp: CFTimeInterval) {
        defer { lastTimestamp = timestamp }
        guard let last = lastTimestamp else { return }
        let dt = min(timestamp - last, 0.1) // don't leap after a hitch
        if let spokenWord {
            // Glide toward the last word heard instead of jumping line to line.
            progress += (Double(spokenWord) / Double(totalWords) - progress) * min(dt * 5, 1)
            return
        }
        progress += dt * (wpm / 60) / Double(totalWords)
        if progress >= 1 {
            progress = 1
            pause()
        }
    }
}

/// CADisplayLink retains its target; the proxy avoids a retain cycle.
private final class DisplayLinkProxy: NSObject {
    weak var engine: PrompterEngine?
    init(_ engine: PrompterEngine) { self.engine = engine }
    @objc func tick(_ link: CADisplayLink) {
        guard let engine else { link.invalidate(); return }
        engine.step(link.targetTimestamp)
    }
}
