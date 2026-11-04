// Local Factory 課題 pm-day-09 の見える試験と隠し試験(HarnessTasks/pm-day-09)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate let nine = Date(timeIntervalSince1970: 1_800_000_000)

fileprivate func piece(_ minutes: Double, _ seconds: TimeInterval, id: UUID = UUID()) -> DayTimeline.Piece {
    DayTimeline.Piece(id: id, recordedAt: nine.addingTimeInterval(minutes * 60), duration: seconds)
}

@Test fileprivate func piecesAreLaidEndToEndInRecordingOrder() {
    let a = UUID(), b = UUID()
    let line = DayTimeline(pieces: [piece(20, 600, id: b), piece(0, 600, id: a)])
    #expect(line.segments.map(\.id) == [a, b])
    #expect(line.segments.map(\.offset) == [0, 600])
    #expect(line.total == 1200)
    #expect(line.start(of: b) == 600)
}

@Test fileprivate func aPositionGivesThePieceAndTheClockTime() {
    let line = DayTimeline(pieces: [piece(0, 600), piece(20, 600)])
    // 15 minutes into the day's audio is 5 minutes into the second piece, recorded at 9:25 (the gap is skipped).
    #expect(line.locate(900) == DayTimeline.Position(index: 1, offsetInPiece: 300, clock: nine.addingTimeInterval(25 * 60)))
}

@Test fileprivate func nothingToPlay() {
    #expect(DayTimeline(pieces: []).locate(0) == nil)
}

@Test fileprivate func holdoutEmptyOrBrokenPiecesAreLeftOut() {
    let line = DayTimeline(pieces: [piece(0, 0), piece(10, -5), piece(20, .nan), piece(30, .infinity), piece(40, 60)])
    #expect(line.segments.count == 1)
    #expect(line.total == 60)
}

@Test fileprivate func holdoutTheBoundaryBelongsToTheNextPiece() {
    let line = DayTimeline(pieces: [piece(0, 600), piece(20, 600)])
    #expect(line.locate(600)?.index == 1)
    #expect(line.locate(600)?.offsetInPiece == 0)
    #expect(line.locate(599.5)?.index == 0)
}

@Test fileprivate func holdoutOutsideTheDayIsClamped() {
    let line = DayTimeline(pieces: [piece(0, 600), piece(20, 600)])
    #expect(line.locate(-30) == DayTimeline.Position(index: 0, offsetInPiece: 0, clock: nine))
    #expect(line.locate(5000) == DayTimeline.Position(index: 1, offsetInPiece: 600, clock: nine.addingTimeInterval(30 * 60)))
    #expect(line.locate(1200)?.index == 1)
}

@Test fileprivate func holdoutSameRecordingTimeKeepsTheGivenOrder() {
    let a = UUID(), b = UUID()
    let line = DayTimeline(pieces: [piece(0, 10, id: a), piece(0, 20, id: b)])
    #expect(line.segments.map(\.id) == [a, b])
    #expect(line.segments[1].offset == 10)
}

@Test fileprivate func holdoutUnknownPieceHasNoStart() {
    #expect(DayTimeline(pieces: [piece(0, 10)]).start(of: UUID()) == nil)
}

@Test fileprivate func holdoutANonFiniteTimeIsTheStart() {
    #expect(DayTimeline(pieces: [piece(0, 10)]).locate(.nan)?.offsetInPiece == 0)
}
