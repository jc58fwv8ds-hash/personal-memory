import Foundation

/// Searching past speech by phrase, speaker and day (2026-12-15, Factory instruction: search is the core).
/// Both records are searched and labelled: the verbatim transcript (原文) and the readable record (清書) are
/// kept apart, so a hit says which one it came from. Query words separated by spaces must all appear in a line;
/// "話者2" in the query (or the speaker argument) limits hits to that speaker's lines.
public enum TranscriptSearch {
    public enum Source: String, Equatable, Sendable { case transcript = "原文", clean = "清書" }
    public struct Hit: Equatable, Sendable {
        public let day: Date
        public let time: String
        public let speaker: Int?
        public let source: Source
        public let line: String
        public init(day: Date, time: String, speaker: Int?, source: Source, line: String) {
            self.day = day; self.time = time; self.speaker = speaker; self.source = source; self.line = line
        }
    }
    public struct DayText: Sendable {
        public let day: Date
        public let transcript: String
        public let clean: String
        public init(day: Date, transcript: String, clean: String) {
            self.day = day; self.transcript = transcript; self.clean = clean
        }
    }

    public static func search(_ query: String, speaker: Int? = nil, in days: [DayText], limit: Int = 200) -> [Hit] {
        var wantedSpeaker = speaker
        var words: [String] = []
        for word in query.split(whereSeparator: { $0.isWhitespace }).map(String.init) {
            if let match = word.firstMatch(of: /^話者(\d+)$/), let number = Int(match.1) {
                wantedSpeaker = number
            } else {
                words.append(word)
            }
        }
        guard !words.isEmpty || wantedSpeaker != nil else { return [] }
        var hits: [Hit] = []
        for dayText in days.sorted(by: { $0.day > $1.day }) {
            for (source, text) in [(Source.transcript, dayText.transcript), (Source.clean, dayText.clean)] {
                for rawLine in text.components(separatedBy: "\n") where !rawLine.isEmpty {
                    let parsed = parse(rawLine)
                    if let wantedSpeaker, parsed.speaker != wantedSpeaker { continue }
                    guard words.allSatisfy({ parsed.body.localizedCaseInsensitiveContains($0) }) else { continue }
                    hits.append(Hit(day: dayText.day, time: parsed.time, speaker: parsed.speaker, source: source, line: rawLine))
                    if hits.count >= limit { return hits }
                }
            }
        }
        return hits
    }

    /// "[HH:mm] 話者N: body" / "[HH:mm] body" / plain body.
    static func parse(_ line: String) -> (time: String, speaker: Int?, body: String) {
        var rest = Substring(line)
        var time = ""
        if let match = rest.firstMatch(of: /^\[(\d{2}:\d{2})\]\s*/) {
            time = String(match.1)
            rest = rest[match.range.upperBound...]
        }
        var speaker: Int?
        if let match = rest.firstMatch(of: /^話者(\d+)[:：]\s*/) {
            speaker = Int(match.1)
            rest = rest[match.range.upperBound...]
        }
        return (time, speaker, String(rest))
    }
}
