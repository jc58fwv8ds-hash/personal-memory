import Foundation

/// Turns what the recognizer heard in one piece into "[HH:mm] text" lines (2026-10-27). The new recognizer takes a whole
/// 10-minute piece and reports each phrase with its time, so every line carries the clock time it was said, not only
/// the piece's start. Nothing heard is dropped: every non-empty phrase appears in order.
public enum TranscriptAssembler {
    public struct Phrase: Equatable, Sendable {
        /// Seconds from the start of the piece.
        public let start: TimeInterval
        public let end: TimeInterval
        public let text: String
        /// The voice heard most in the phrase (SpeakerTurns), nil when not known.
        public let speaker: Int?
        /// Another recognizer's text for the same part (AltHearing, 2026-11-01), nil when none.
        public let alternative: String?
        public init(start: TimeInterval, end: TimeInterval, text: String, speaker: Int? = nil, alternative: String? = nil) {
            self.start = start; self.end = end; self.text = text; self.speaker = speaker; self.alternative = alternative
        }
    }

    /// Starts the line under a line that shows another recognizer's text (2026-11-01).
    public static let alternativeMark = "　↳ 別の聞き取り: "
    /// Marks a line whose phrase only another recognizer heard.
    public static let alternativeOnly = "(別の聞き取りのみ) "

    /// The piece's lines, joined with newlines.
    public static func lines(_ phrases: [Phrase], pieceStart: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"

        var items: [(time: String, text: String, start: TimeInterval, end: TimeInterval, order: Int, speaker: Int?, alternative: String?, altOnly: Bool)] = []
        for (order, phrase) in phrases.enumerated() {
            guard phrase.start.isFinite else { continue }
            let start = max(0, phrase.start)
            let text = phrase.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let alternative = phrase.alternative?.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasAlt = !(alternative?.isEmpty ?? true)
            if text.isEmpty && !hasAlt { continue }
            let date = pieceStart.addingTimeInterval(start)
            items.append((time: formatter.string(from: date), text: text, start: start, end: phrase.end, order: order, speaker: phrase.speaker, alternative: hasAlt ? alternative : nil, altOnly: text.isEmpty))
        }

        // Swift's sort is not stable: equal starts keep the given order through `order`.
        items.sort { ($0.start, $0.order) < ($1.start, $1.order) }

        var result: [String] = []
        var previous: (time: String, text: String, start: TimeInterval, end: TimeInterval, order: Int, speaker: Int?, alternative: String?, altOnly: Bool)?
        var mainLineIndex: Int? = nil
        for item in items {
            // Compared with the previous phrase, not with items[result.count - 1]: once phrases are joined,
            // line numbers and phrase numbers differ.
            if let prev = previous, let main = mainLineIndex, !item.altOnly, !prev.altOnly {
                let prevEnd = prev.end.isFinite ? prev.end : prev.start
                if item.time == prev.time && item.start - prevEnd < 3 && item.speaker == prev.speaker {
                    result[main] += item.text
                    if let alt = item.alternative {
                        result.append("\(Self.alternativeMark)\(alt)")
                    }
                    previous = item
                    continue
                }
            }
            if let speaker = item.speaker {
                result.append("[\(item.time)] 話者\(speaker + 1): \(item.altOnly ? Self.alternativeOnly + (item.alternative ?? "") : item.text)")
            } else {
                result.append("[\(item.time)] \(item.altOnly ? Self.alternativeOnly + (item.alternative ?? "") : item.text)")
            }
            mainLineIndex = result.count - 1
            if !item.altOnly, let alt = item.alternative {
                result.append("\(Self.alternativeMark)\(alt)")
            }
            previous = item
        }

        return result.joined(separator: "\n")
    }
}
