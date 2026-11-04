import Foundation

/// Whether a piece's transcript looks complete (2026-10-27). The old recognizer gave up partway through long talk and the
/// app could not tell; a day record must not lose words silently. Speech is measured from the audio level, one value
/// per second (dBFS); talk is about 300 characters a minute in Japanese, so far fewer means words were dropped.
public enum TranscriptCoverage {
    public enum Verdict: Equatable, Sendable {
        /// Too little speech to judge.
        case quiet
        case complete
        /// Fewer characters than `expectedAtLeast` for the speech heard.
        case suspect(expectedAtLeast: Int)
    }

    /// Seconds whose level is at or above `threshold`.
    public static func speechSeconds(levels: [Float], threshold: Float) -> Int {
        levels.filter { $0.isFinite && $0 >= threshold }.count
    }

    /// Characters in a transcript, without the "[HH:mm] " marks and white space.
    public static func characters(in transcript: String) -> Int {
        transcript
            .components(separatedBy: "\n")
            .reduce(0) { total, line in
                var rest = line
                if rest.hasPrefix("[") {
                    let chars = Array(rest)
                    // "[HH:mm] " is eight characters: the closing bracket is chars[6], the space chars[7].
                    if chars.count >= 8,
                       chars[1].isNumber, chars[2].isNumber, chars[3] == ":",
                       chars[4].isNumber, chars[5].isNumber, chars[6] == "]", chars[7] == " " {
                        rest = String(chars.dropFirst(8))
                    }
                }
                return total + rest.filter { !$0.isWhitespace }.count
            }
    }

    public static func assess(speechSeconds: Int, characters: Int) -> Verdict {
        let seconds = max(0, speechSeconds)
        let chars = max(0, characters)
        guard seconds >= 20 else { return .quiet }
        let expected = seconds * 4 / 3
        return chars >= expected ? .complete : .suspect(expectedAtLeast: expected)
    }
}
