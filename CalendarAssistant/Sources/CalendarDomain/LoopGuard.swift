import Foundation

/// Repetition loops inside one ASR part (2026-12-15): the all-days Cohere rewrite found 18 of 513 chunks with a
/// repetition index over 0.05; 13 ended in ASR rc=3 with one part cut off at the maximum output (~505-521 chars),
/// the rest finished but looped. VAD parts removed the silence loops; a dense part can still loop. The cure
/// measured on those 18 chunks: split the looping part at its quietest frame in the middle third and re-run ASR
/// on the halves, recursively; one split fixed 15 of 18 and the repetition index fell to 0 in 17 (one 0.062).
/// A part still looping at 3 s or shallower is collapsed to two repeats of the run instead of being kept whole.
public enum LoopGuard {
    /// Fraction of characters covered by 12-character shingles occurring at least 3 times (the rewrite report metric).
    public static func repetition(_ text: String) -> Double {
        let chars = Array(cleaned(text))
        guard chars.count >= 36 else { return 0 }
        var counts: [String: Int] = [:]
        for i in 0...(chars.count - 12) { counts[String(chars[i..<(i + 12)]), default: 0] += 1 }
        let hot = Set(counts.filter { $0.value >= 3 }.keys)
        guard !hot.isEmpty else { return 0 }
        var covered = [Bool](repeating: false, count: chars.count)
        for i in 0...(chars.count - 12) where hot.contains(String(chars[i..<(i + 12)])) {
            for k in i..<(i + 12) { covered[k] = true }
        }
        return Double(covered.filter { $0 }.count) / Double(chars.count)
    }

    /// Whether one part's text is a loop: repeated shingles, a short unit repeated 8+ times in a row, or far more
    /// characters than the seconds can hold (normal Japanese is well under 15 chars/s).
    public static func isLoop(_ text: String, durationSeconds: Double) -> Bool {
        let chars = Array(cleaned(text))
        if repetition(text) > 0.08 { return true }
        if longestRun(chars, maxUnit: 4) >= 8 { return true }
        return durationSeconds > 0 && chars.count > 80 && Double(chars.count) / durationSeconds > 15
    }

    /// The text with the earliest run of 6+ repeats (unit 1-12 chars) cut after two repeats; unchanged if none.
    public static func collapsed(_ text: String) -> String {
        let chars = Array(text)
        var best: (start: Int, unit: Int)?
        for unit in 1...12 {
            var i = 0
            while i + unit <= chars.count {
                var j = i + unit, n = 1
                while j + unit <= chars.count, Array(chars[j..<(j + unit)]) == Array(chars[i..<(i + unit)]) { n += 1; j += unit }
                if n >= 6, best == nil || i < best!.start { best = (i, unit) }
                i += 1
            }
        }
        guard let best else { return text }
        return String(chars[..<(best.start + best.unit * 2)])
    }

    /// Where to split a looping part: its quietest 100 ms frame within the middle third, so both halves keep
    /// enough context. Nil when the part is too short to split usefully.
    public static func splitFrame(_ part: Range<Int>, levels: [Float]) -> Int? {
        guard part.count >= 20 else { return nil }
        let lo = part.lowerBound + part.count / 3, hi = part.upperBound - part.count / 3
        guard lo <= hi, hi < levels.count else { return nil }
        return (lo...hi).min { levels[$0] < levels[$1] }
    }

    private static func cleaned(_ text: String) -> String {
        String(text.filter { !" \t\u{3000}。、,.・「」『』（）()：:；;！!？?-—…".contains($0) })
    }

    private static func longestRun(_ chars: [Character], maxUnit: Int) -> Int {
        var best = 0
        for unit in 1...maxUnit {
            var i = 0
            while i + unit <= chars.count {
                var j = i + unit, n = 1
                while j + unit <= chars.count, Array(chars[j..<(j + unit)]) == Array(chars[i..<(i + unit)]) { n += 1; j += unit }
                best = max(best, n)
                i += 1
            }
        }
        return best
    }
}
