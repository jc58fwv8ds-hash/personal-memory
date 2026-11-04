// Local Factory 課題 pm-audit-01 の見える試験と隠し試験(HarnessTasks/pm-audit-01)。
import Foundation
import Testing
@testable import SessionDomain
fileprivate let t0 = Date(timeIntervalSince1970: 1_800_000_000)
fileprivate func piece(_ n: Int, start: TimeInterval, end: TimeInterval, duration: TimeInterval? = nil, ends: Bool? = false) -> SessionAudit.Piece {
    SessionAudit.Piece(sequence: n, start: t0.addingTimeInterval(start), end: t0.addingTimeInterval(end), duration: duration ?? (end - start), endsSession: ends)
}

@Test fileprivate func aWholeClosedSessionHasNoIssues() {
    let report = SessionAudit.audit([piece(1, start: 0, end: 600), piece(2, start: 600, end: 900, ends: true)])
    #expect(report == SessionAudit.Report(missing: [], closed: true, gaps: []))
}

@Test fileprivate func aMissingMiddlePieceIsFound() {
    let report = SessionAudit.audit([piece(1, start: 0, end: 600), piece(3, start: 1200, end: 1500, ends: true)])
    #expect(report.missing == [2])
    // The missing piece is reported as missing, not as a gap between 1 and 3.
    #expect(report.gaps.isEmpty)
}

@Test fileprivate func audioShorterThanItsWallTimeIsAGap() {
    let report = SessionAudit.audit([piece(1, start: 0, end: 600, duration: 540, ends: true)])
    #expect(report.gaps == [.withinPiece(sequence: 1, seconds: 60)])
}

@Test fileprivate func holdoutARolloverLastPieceIsNotClosed() {
    #expect(SessionAudit.audit([piece(1, start: 0, end: 600)]).closed == false)
    #expect(SessionAudit.audit([piece(1, start: 0, end: 600, ends: nil)]).closed == false)
}

@Test fileprivate func holdoutOrderAndDuplicatesDoNotMatter() {
    let report = SessionAudit.audit([piece(3, start: 1200, end: 1300, ends: true), piece(1, start: 0, end: 600), piece(1, start: 0, end: 600), piece(2, start: 600, end: 1200)])
    #expect(report == SessionAudit.Report(missing: [], closed: true, gaps: []))
}

@Test fileprivate func holdoutSmallDifferencesAreWithinTolerance() {
    let report = SessionAudit.audit([piece(1, start: 0, end: 600, duration: 598.5), piece(2, start: 601.9, end: 900, ends: true)])
    #expect(report.gaps.isEmpty)
    let strict = SessionAudit.audit([piece(1, start: 0, end: 600, duration: 598.5), piece(2, start: 601.9, end: 900, ends: true)], tolerance: 1)
    #expect(strict.gaps.count == 2)
    if case .withinPiece(let n, let s) = strict.gaps.first { #expect(n == 1 && abs(s - 1.5) < 0.001) } else { Issue.record("first gap") }
}

@Test fileprivate func holdoutUnknownDurationSkipsTheWithinCheck() {
    let p = SessionAudit.Piece(sequence: 1, start: t0, end: t0.addingTimeInterval(600), duration: nil, endsSession: true)
    #expect(SessionAudit.audit([p]).gaps.isEmpty)
}

@Test fileprivate func holdoutSeveralMissingAndAMissingFirst() {
    #expect(SessionAudit.audit([piece(2, start: 600, end: 1200), piece(5, start: 2400, end: 2500, ends: true)]).missing == [1, 3, 4])
}

@Test fileprivate func holdoutGapsAreOnlyBetweenNeighbours() {
    let report = SessionAudit.audit([piece(1, start: 0, end: 600), piece(3, start: 1500, end: 1600, ends: true)])
    #expect(report.gaps.isEmpty)
}

@Test fileprivate func holdoutGapsAreInSequenceOrderWithinFirst() {
    let report = SessionAudit.audit([piece(2, start: 610, end: 1200, duration: 500, ends: true), piece(1, start: 0, end: 600, duration: 590)])
    #expect(report.gaps == [.withinPiece(sequence: 1, seconds: 10), .betweenPieces(after: 1, seconds: 10), .withinPiece(sequence: 2, seconds: 90)])
}

@Test fileprivate func holdoutNothingIsEmpty() {
    #expect(SessionAudit.audit([]) == SessionAudit.Report(missing: [], closed: false, gaps: []))
}
