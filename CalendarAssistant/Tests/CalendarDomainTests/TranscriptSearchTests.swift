import Foundation
import Testing
@testable import CalendarDomain

@Suite struct TranscriptSearchTests {
    private var days: [TranscriptSearch.DayText] {
        let day1 = Date(timeIntervalSince1970: 1_700_000_000)
        let day2 = day1.addingTimeInterval(86_400)
        return [
            .init(day: day1, transcript: "[09:12] 話者1: 中央区の立候補受付要領を確認しました\n[09:15] 話者2: 明日までに提出します",
                  clean: "[09:12] 立候補の受付要領を確認した。"),
            .init(day: day2, transcript: "[14:00] 話者1: 受付は終わりました", clean: ""),
        ]
    }
    @Test func findsPhraseInBothRecordsLabelled() {
        let hits = TranscriptSearch.search("受付要領", in: days)
        #expect(hits.count == 2)
        #expect(Set(hits.map(\.source)) == [.transcript, .clean])
        #expect(hits.first { $0.source == .transcript }?.speaker == 1)
        #expect(hits.first { $0.source == .transcript }?.time == "09:12")
    }
    @Test func speakerFilterInQueryAndArgument() {
        #expect(TranscriptSearch.search("話者2 提出", in: days).count == 1)
        #expect(TranscriptSearch.search("受付", speaker: 2, in: days).isEmpty)
    }
    @Test func allWordsMustAppearAndNewestFirst() {
        #expect(TranscriptSearch.search("受付 明日", in: days).isEmpty)
        let hits = TranscriptSearch.search("受付", in: days)
        #expect(hits.first?.time == "14:00")
    }
    @Test func emptyQueryFindsNothing() {
        #expect(TranscriptSearch.search("  ", in: days).isEmpty)
    }
}
