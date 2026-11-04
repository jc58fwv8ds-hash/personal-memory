// Local Factory 課題 pm-export-01 の見える試験と隠し試験(HarnessTasks/pm-export-01)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate let eight = Date(timeIntervalSince1970: 1_800_000_000)

fileprivate func at(_ minutes: Double) -> Date { eight.addingTimeInterval(minutes * 60) }

@Test fileprivate func aRangeCutsThePiecesItTouches() {
    let a = UUID(), b = UUID(), c = UUID()
    let pieces = [DayAudioRange.Piece(id: a, recordedAt: at(0), duration: 600),
                  DayAudioRange.Piece(id: b, recordedAt: at(10), duration: 600),
                  DayAudioRange.Piece(id: c, recordedAt: at(30), duration: 600)]
    let slices = DayAudioRange.slices(pieces, from: at(5), to: at(12))
    #expect(slices == [DayAudioRange.Slice(id: a, start: 300, end: 600), DayAudioRange.Slice(id: b, start: 0, end: 120)])
    #expect(DayAudioRange.seconds(slices) == 420)
}

@Test fileprivate func theWholeDayTakesEveryPieceWhole() {
    let a = UUID(), b = UUID()
    let pieces = [DayAudioRange.Piece(id: b, recordedAt: at(30), duration: 600), DayAudioRange.Piece(id: a, recordedAt: at(0), duration: 600)]
    #expect(DayAudioRange.slices(pieces, from: at(-60), to: at(24 * 60)) == [DayAudioRange.Slice(id: a, start: 0, end: 600),
                                                                              DayAudioRange.Slice(id: b, start: 0, end: 600)])
}

@Test fileprivate func anEmptyRangeHasNothing() {
    let pieces = [DayAudioRange.Piece(id: UUID(), recordedAt: at(0), duration: 600)]
    #expect(DayAudioRange.slices(pieces, from: at(5), to: at(5)).isEmpty)
}

@Test fileprivate func holdoutAReversedRangeHasNothing() {
    let pieces = [DayAudioRange.Piece(id: UUID(), recordedAt: at(0), duration: 600)]
    #expect(DayAudioRange.slices(pieces, from: at(8), to: at(2)).isEmpty)
}

@Test fileprivate func holdoutARangeInAGapHasNothing() {
    let pieces = [DayAudioRange.Piece(id: UUID(), recordedAt: at(0), duration: 600), DayAudioRange.Piece(id: UUID(), recordedAt: at(30), duration: 600)]
    #expect(DayAudioRange.slices(pieces, from: at(12), to: at(25)).isEmpty)
}

@Test fileprivate func holdoutTouchingAnEdgeIsNotInside() {
    let a = UUID()
    let pieces = [DayAudioRange.Piece(id: a, recordedAt: at(0), duration: 600)]
    #expect(DayAudioRange.slices(pieces, from: at(10), to: at(20)).isEmpty)
    #expect(DayAudioRange.slices(pieces, from: at(-5), to: at(0)).isEmpty)
}

@Test fileprivate func holdoutBrokenPiecesAreLeftOut() {
    let ok = UUID()
    let pieces = [DayAudioRange.Piece(id: UUID(), recordedAt: at(0), duration: 0), DayAudioRange.Piece(id: UUID(), recordedAt: at(1), duration: -3),
                  DayAudioRange.Piece(id: UUID(), recordedAt: at(2), duration: .nan), DayAudioRange.Piece(id: UUID(), recordedAt: at(3), duration: .infinity),
                  DayAudioRange.Piece(id: ok, recordedAt: at(4), duration: 60)]
    #expect(DayAudioRange.slices(pieces, from: at(0), to: at(60)) == [DayAudioRange.Slice(id: ok, start: 0, end: 60)])
}

@Test fileprivate func holdoutSameRecordingTimeKeepsTheGivenOrder() {
    let a = UUID(), b = UUID()
    let pieces = [DayAudioRange.Piece(id: a, recordedAt: at(0), duration: 10), DayAudioRange.Piece(id: b, recordedAt: at(0), duration: 20)]
    #expect(DayAudioRange.slices(pieces, from: at(0), to: at(1)).map(\.id) == [a, b])
}

@Test fileprivate func holdoutARangeInsideOnePiece() {
    let a = UUID()
    let pieces = [DayAudioRange.Piece(id: a, recordedAt: at(0), duration: 600)]
    #expect(DayAudioRange.slices(pieces, from: at(2), to: at(3)) == [DayAudioRange.Slice(id: a, start: 120, end: 180)])
}

@Test fileprivate func holdoutNoSlicesNoSeconds() {
    #expect(DayAudioRange.seconds([]) == 0)
}
