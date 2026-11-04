import Foundation

/// Text the recognizer invents in silence or from television (2026-10-28), found after transcription and before the
/// readable record. Nothing is lost: the transcript itself is kept as it was; this returns the text to hand on and a
/// list of what was left out or shortened, which is recorded.
public enum HallucinationGuard {
    public enum Reason: Equatable, Sendable {
        /// The line is only a phrase recognizers are known to invent ("ご視聴ありがとうございました").
        case knownPhrase(String)
        /// A short run repeated many times (",,,,,,", "はいはいはいはいはいはい") was shortened to two.
        case repetition(String)
    }
    public struct Finding: Equatable, Sendable {
        public let line: Int
        public let reason: Reason
        public init(line: Int, reason: Reason) { self.line = line; self.reason = reason }
    }
    public static let knownPhrases = ["ご視聴ありがとうございました", "ご覧いただきありがとうございました", "チャンネル登録", "最後までご視聴"]

    public static func check(_ text: String, extraPhrases: [String] = []) -> (kept: String, findings: [Finding]) {
        let phrases = (knownPhrases + extraPhrases).filter { !$0.isEmpty }
        let lines = text.components(separatedBy: "\n")
        var keptLines: [String] = []
        var findings: [Finding] = []
        for (index, rawLine) in lines.enumerated() {
            let line = rawLine
            // Only the matching uses the line without its "[HH:mm] " mark; the kept line keeps it.
            let body = line.replacing(#/^\[\d{2}:\d{2}\] /#, with: "")
            let normalized = String(body.filter { !" \t\u{3000}。、,.!?！？「」『』…・".contains($0) })
            if let phrase = phrases.first(where: { $0 == normalized }) {
                findings.append(Finding(line: index, reason: .knownPhrase(phrase)))
                continue
            }
            var collapsed = line
            for size in 1...4 {
                var first: String?
                var i = 0
                while i + size * 6 <= collapsed.count {
                    let start = collapsed.index(collapsed.startIndex, offsetBy: i)
                    let end = collapsed.index(start, offsetBy: size)
                    let unit = String(collapsed[start..<end])
                    var j = i + size
                    var count = 1
                    while j + size <= collapsed.count {
                        let s = collapsed.index(collapsed.startIndex, offsetBy: j)
                        let e = collapsed.index(s, offsetBy: size)
                        if String(collapsed[s..<e]) == unit { count += 1; j += size } else { break }
                    }
                    if count >= 6 {
                        if first == nil { first = unit }
                        let keepEnd = collapsed.index(collapsed.startIndex, offsetBy: i + size * 2)
                        let dropEnd = collapsed.index(collapsed.startIndex, offsetBy: j)
                        collapsed.removeSubrange(keepEnd..<dropEnd)
                        i += size * 2
                    } else {
                        i += 1
                    }
                }
                if let unit = first {
                    findings.append(Finding(line: index, reason: .repetition(unit)))
                }
            }
            keptLines.append(collapsed)
        }
        let joined = keptLines.joined(separator: "\n")
        let kept = joined.trimmingCharacters(in: .whitespacesAndNewlines)
        return (kept, findings)
    }
}
