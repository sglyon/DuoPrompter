import Testing
@testable import DuoPrompter

/// Feeds spoken words through a matcher the way VoiceFollower does, returning the cursor after each word.
private func follow(_ script: String, saying spoken: String, from start: Int = 0) -> (cursor: Int, offScript: Bool) {
    var m = ScriptMatcher(script: script)
    var cursor = start
    for w in spoken.split(separator: " ") {
        if let next = m.hear(String(w), cursor: cursor) { cursor = next }
    }
    return (cursor, m.isOffScript)
}

private let script = """
Hi, welcome to the channel. Today we're looking at — three ways to improve your morning routine. \
First, put your phone in another room before bed. Second, drink a glass of water as soon as you wake up. \
Third, write down one thing you want to finish before lunch.
"""
// Word indices (whitespace tokens): "Hi,"=0 … "channel."=4, "Today"=5, "—"=9, "three"=10, "First,"=17, "Second,"=26, "glass"=29

@Test func readingStraightThroughAdvancesWordByWord() {
    #expect(follow(script, saying: "hi welcome to the channel").cursor == 5)
    #expect(follow(script, saying: "hi welcome to the channel today we're looking at three ways").cursor == 12)
}

@Test func punctuationOnlyTokensAreSkipped() {
    // "—" sits between "at" and "three"; lining words up must step over it.
    #expect(follow(script, saying: "we're looking at three ways", from: 6).cursor == 12)
}

@Test func goingOffScriptHoldsPlaceThenResumes() {
    let off = follow(script, saying: "hi welcome to the channel so um I actually wanted to say something else")
    #expect(off.cursor == 5)
    #expect(off.offScript)

    let back = follow(script, saying: "hi welcome to the channel so um I actually wanted to say something else today we're looking")
    #expect(back.cursor == 8)
    #expect(!back.offScript)
}

@Test func toleratesDroppedAndMisheardWords() {
    // "the" dropped, "channel" heard as "channels".
    #expect(follow(script, saying: "hi welcome to channels today").cursor == 6)
}

@Test func skippingAheadAndReReading() {
    // Skip from the intro straight to "Second, drink a glass".
    #expect(follow(script, saying: "second drink a glass", from: 5).cursor == 30)
    // Restart a sentence already read.
    #expect(follow(script, saying: "second drink a glass of water as soon second drink a glass", from: 26).cursor == 30)
}

@Test func commonWordsFarAheadDontCauseJumps() {
    // "a glass of" appears ~20 words ahead; two loose words shouldn't pull the cursor there.
    #expect(follow(script, saying: "hi welcome to the channel so a glass", from: 0).cursor == 5)
}

@Test func accidentallySkippedWordsPickUpWhereYouRejoin() {
    // Skips "looking at": back in sync after "three ways", then keeps going.
    #expect(follow(script, saying: "today we're three ways to improve", from: 5).cursor == 14)
    // Skips "in another" mid-sentence.
    #expect(follow(script, saying: "first put your phone room before bed", from: 17).cursor == 26)
    // Skips 7 words: rejoining that far ahead takes 3 script words in a row.
    #expect(follow(script, saying: "we're looking your morning routine first", from: 6).cursor == 18)
}
