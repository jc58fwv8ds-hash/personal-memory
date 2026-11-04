import Foundation

/// Who speaks where in one piece (2026-11-01), from speech.cpp's `diarize` (Nemotron diarization). The user found that
/// lines spoken by different people ran together; each transcribed part is labeled with the voice heard most in it.
/// Speaker numbers are the model's, from 0 in the order voices first speak in that piece: they do not carry over to
/// the next piece.
public enum SpeakerTurns {
    public struct Turn: Equatable, Sendable {
        public let start: TimeInterval
        public let end: TimeInterval
        public let speaker: Int
        public init(start: TimeInterval, end: TimeInterval, speaker: Int) { self.start = start; self.end = end; self.speaker = speaker }
    }

    /// Turns from `speech diarize --format text` output: one "FILE<TAB>START<TAB>END<TAB>SPEAKER" line per turn.
    public static func parse(_ output: String) -> [Turn] {
        var turns: [Turn] = []
        // A trailing closure cannot end a for-in sequence: the closures are passed in parentheses.
        for line in output.components(separatedBy: "\n").flatMap({ $0.components(separatedBy: "\r") }).filter({ !$0.isEmpty }) {
            let fields = line.components(separatedBy: "\t")
            guard fields.count == 4,
                  let start = Double(fields[1]),
                  let end = Double(fields[2]),
                  let speaker = Int(fields[3]),
                  start.isFinite, end.isFinite, end > start, speaker >= 0
            else { continue }
            turns.append(Turn(start: start, end: end, speaker: speaker))
        }
        return turns
    }

    /// The speaker heard longest between `start` and `end`; nil when no turn overlaps.
    public static func speaker(from start: TimeInterval, to end: TimeInterval, in turns: [Turn]) -> Int? {
        guard start.isFinite, end.isFinite, end > start else { return nil }
        var totals: [Int: TimeInterval] = [:]
        for turn in turns {
            let overlap = min(end, turn.end) - max(start, turn.start)
            if overlap > 0 { totals[turn.speaker, default: 0] += overlap }
        }
        // A tie goes to the lower number.
        guard let best = totals.max(by: { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }) else { return nil }
        return best.key
    }
}
