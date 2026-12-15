import Foundation
import CalendarDomain

/// Searching past speech across every saved day (2026-12-15): phrase, speaker ("話者2" in the query) and day,
/// over both the verbatim transcript and the readable record, labelled by which one matched. This is the core
/// the Factory instruction asks for; the day list shows the hits and tapping one opens that day.
extension DaySession {
    func search(_ query: String) -> [TranscriptSearch.Hit] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = Calendar.current.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let files = (try? FileManager.default.contentsOfDirectory(at: transcriptBook.directory, includingPropertiesForKeys: nil)) ?? []
        var dayTexts: [TranscriptSearch.DayText] = []
        for file in files where file.lastPathComponent.hasSuffix(".transcript.json") {
            let name = String(file.lastPathComponent.dropLast(".transcript.json".count))
            guard let day = formatter.date(from: name),
                  let transcript = try? transcriptBook.load(day: day) else { continue }
            let clean = (try? cleanBook.load(day: day)) ?? DayClean()
            dayTexts.append(.init(day: day,
                                  transcript: DayTranscriptBook.text(of: transcript, timeZone: .current),
                                  clean: DayCleanBook.text(of: clean, timeZone: .current)))
        }
        return TranscriptSearch.search(query, in: dayTexts)
    }
}
