// Local Factory 課題 pm-day-11 の見える試験と隠し試験(HarnessTasks/pm-day-11)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate let nine = Date(timeIntervalSince1970: 1_799_971_200)
// 09:00-09:10 and 09:20-09:30, laid end to end as 0-600 and 600-1200.
fileprivate let twoPieces = DayTimeline(pieces: [
    .init(id: UUID(), recordedAt: nine, duration: 600),
    .init(id: UUID(), recordedAt: nine.addingTimeInterval(1200), duration: 600),
])

@Test fileprivate func aMomentInsideAPieceIsThatMoment() {
    #expect(twoPieces.offset(at: nine.addingTimeInterval(90)) == 90)
    #expect(twoPieces.offset(at: nine.addingTimeInterval(1200 + 30)) == 630)
}

@Test fileprivate func aMomentInAGapStartsTheNextPiece() {
    #expect(twoPieces.offset(at: nine.addingTimeInterval(900)) == 600)
}

@Test fileprivate func holdoutNothingToPlayIsNil() {
    #expect(DayTimeline(pieces: []).offset(at: nine) == nil)
}

@Test fileprivate func holdoutBeforeTheFirstPieceIsTheStartAndAfterTheLastIsTheEnd() {
    #expect(twoPieces.offset(at: nine.addingTimeInterval(-3600)) == 0)
    #expect(twoPieces.offset(at: nine.addingTimeInterval(1800)) == 1200)
    #expect(twoPieces.offset(at: nine.addingTimeInterval(7200)) == 1200)
}

@Test fileprivate func holdoutTheEndOfAPieceIsTheNextPiece() {
    #expect(twoPieces.offset(at: nine.addingTimeInterval(600)) == 600)
    #expect(twoPieces.offset(at: nine) == 0)
}

@Test fileprivate func holdoutPiecesGivenOutOfOrderAreLaidOutByTime() {
    let timeline = DayTimeline(pieces: [
        .init(id: UUID(), recordedAt: nine.addingTimeInterval(1200), duration: 300),
        .init(id: UUID(), recordedAt: nine, duration: 600),
    ])
    #expect(timeline.offset(at: nine.addingTimeInterval(1260)) == 660)
}
