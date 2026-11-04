// Local Factory 課題 pm-asr-03 の見える試験と隠し試験(HarnessTasks/pm-asr-03)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate let tokyo = TimeZone(identifier: "Asia/Tokyo")!
fileprivate let start = Date(timeIntervalSince1970: 1_793_058_300)   // 2026-10-27 08:45 Tokyo

@Test fileprivate func aPieceThatAlreadyCarriesTimesIsNotMarkedAgain() {
    let day = DayTranscript(pieces: [UUID().uuidString: PieceTranscript(start: start, text: "[08:47] おはよう\n[08:50] 行ってきます")])
    #expect(DayTranscriptBook.text(of: day, timeZone: tokyo) == "[08:47] おはよう\n[08:50] 行ってきます")
}

@Test fileprivate func aPieceWithoutTimesGetsItsStart() {
    let day = DayTranscript(pieces: [UUID().uuidString: PieceTranscript(start: start, text: "おはよう")])
    #expect(DayTranscriptBook.text(of: day, timeZone: tokyo) == "[08:45] おはよう")
}

@Test fileprivate func holdoutBothKindsInTimeOrder() {
    let day = DayTranscript(pieces: [
        UUID().uuidString: PieceTranscript(start: start.addingTimeInterval(600), text: "[08:57] 二つ目"),
        UUID().uuidString: PieceTranscript(start: start, text: "一つ目"),
    ])
    #expect(DayTranscriptBook.text(of: day, timeZone: tokyo) == "[08:45] 一つ目\n[08:57] 二つ目")
}

@Test fileprivate func holdoutAMarkLaterInTheTextIsNotEnough() {
    let day = DayTranscript(pieces: [UUID().uuidString: PieceTranscript(start: start, text: "会議は[09:00] から")])
    #expect(DayTranscriptBook.text(of: day, timeZone: tokyo) == "[08:45] 会議は[09:00] から")
}

@Test fileprivate func holdoutAMarkWithoutTheSpaceOrWithOneDigitIsNotAMark() {
    let a = DayTranscript(pieces: [UUID().uuidString: PieceTranscript(start: start, text: "[08:47]x")])
    let b = DayTranscript(pieces: [UUID().uuidString: PieceTranscript(start: start, text: "[8:47] x")])
    #expect(DayTranscriptBook.text(of: a, timeZone: tokyo) == "[08:45] [08:47]x")
    #expect(DayTranscriptBook.text(of: b, timeZone: tokyo) == "[08:45] [8:47] x")
}

@Test fileprivate func holdoutEmptyPiecesAreStillSkipped() {
    let day = DayTranscript(pieces: [UUID().uuidString: PieceTranscript(start: start, text: "  ")])
    #expect(DayTranscriptBook.text(of: day, timeZone: tokyo) == "")
}
