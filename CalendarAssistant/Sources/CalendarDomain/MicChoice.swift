import Foundation

/// The Watch and the iPhone recorded the same time (2026-11-23, the user: 「いま２つのマイク（iPhoneとApple Watch）で録ってるけど、
/// 精度とかは向上してるよね？」 then 「進めて」): for each stretch, the device whose recognizer wrote more is used.
///
/// Measured before this was built, on 113 stretches of 30 s from 11/12, 11/16 and 11/17 heard by Haas: the two clocks agree
/// within a second or two (the same sentence lands in the same stretch), the iPhone wrote 4660 characters and the Watch 4156,
/// and in some stretches one device wrote a full sentence where the other wrote nothing (the Watch under a sleeve, the iPhone
/// left on another desk). The clocks are close enough to choose a stretch, not to add the two signals, so phrases are taken
/// whole from one device per stretch; nothing is mixed inside a phrase.
public enum MicChoice {
    public static let stretch: TimeInterval = 30
    /// The other device must write at least this many more characters to be chosen, so near-equal stretches stay with
    /// the Watch and the speakers it found.
    public static let margin = 5

    public struct Result<Phrase> {
        public var phrases: [Phrase]
        /// Stretches taken from the second device, and stretches where either device wrote something.
        public var chosen: Int
        public var heard: Int
    }

    /// `first` and `second` are phrases of the same piece, their `start` measured from the same moment (the first device's
    /// piece start). A phrase belongs to the stretch its start falls in. Phrases of the second device that start before 0 or
    /// at or after `length` belong to another piece and are left out.
    public static func choose<Phrase>(first: [Phrase], second: [Phrase], length: TimeInterval,
                                      start: (Phrase) -> TimeInterval, characters: (Phrase) -> Int) -> Result<Phrase> {
        func stretch(_ phrase: Phrase) -> Int { Int((max(0, start(phrase)) / Self.stretch).rounded(.down)) }
        let inside = second.filter { start($0) >= 0 && start($0) < length }
        var firstCount: [Int: Int] = [:], secondCount: [Int: Int] = [:]
        for phrase in first { firstCount[stretch(phrase), default: 0] += characters(phrase) }
        for phrase in inside { secondCount[stretch(phrase), default: 0] += characters(phrase) }
        let fromSecond = Set(secondCount.filter { $0.value >= firstCount[$0.key, default: 0] + Self.margin }.map(\.key))
        let heard = Set(firstCount.filter { $0.value > 0 }.map(\.key)).union(secondCount.filter { $0.value > 0 }.map(\.key))
        let phrases = (first.filter { !fromSecond.contains(stretch($0)) } + inside.filter { fromSecond.contains(stretch($0)) })
            .enumerated().sorted { (start($0.element), $0.offset) < (start($1.element), $1.offset) }.map(\.element)
        return Result(phrases: phrases, chosen: fromSecond.count, heard: heard.count)
    }

    /// The second device's phrases of a piece starting at `pieceStart` whose moment falls in none of the first device's
    /// pieces (`start ..< end`, the same rule `choose` uses to leave a phrase to another piece), so each phrase is used
    /// exactly once: in a stretch choice where the first device recorded, as its own text where only the second did.
    public static func uncovered<Phrase>(_ phrases: [Phrase], pieceStart: Date, firstPieces: [(start: Date, end: Date)],
                                         start: (Phrase) -> TimeInterval) -> [Phrase] {
        phrases.filter { phrase in
            let moment = pieceStart.addingTimeInterval(start(phrase))
            return !firstPieces.contains { $0.start <= moment && moment < $0.end }
        }
    }
}
