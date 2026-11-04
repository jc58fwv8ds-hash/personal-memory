// Local Factory 課題 pm-day-10 の見える試験と隠し試験(HarnessTasks/pm-day-10)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate let t0 = Date(timeIntervalSince1970: 1_800_000_000)

@Test fileprivate func eachPieceBecomesARecordingInTimeOrder() {
    let a = UUID(), b = UUID()
    let transcript = DayTranscript(pieces: [b.uuidString: PieceTranscript(start: t0.addingTimeInterval(600), text: "二つ目"),
                                            a.uuidString: PieceTranscript(start: t0, text: "一つ目")])
    #expect(DayTranscriptBook.recordings(of: transcript)
            == [DayRecording(id: a, startedAt: t0, transcript: "一つ目"), DayRecording(id: b, startedAt: t0.addingTimeInterval(600), transcript: "二つ目")])
}

@Test fileprivate func silentPiecesAreLeftOut() {
    let transcript = DayTranscript(pieces: [UUID().uuidString: PieceTranscript(start: t0, text: " \n ")])
    #expect(DayTranscriptBook.recordings(of: transcript).isEmpty)
}

@Test fileprivate func holdoutKeysThatAreNotUUIDsAreLeftOut() {
    let a = UUID()
    let transcript = DayTranscript(pieces: ["memo": PieceTranscript(start: t0, text: "x"), a.uuidString: PieceTranscript(start: t0, text: "y")])
    #expect(DayTranscriptBook.recordings(of: transcript).map(\.id) == [a])
}

@Test fileprivate func holdoutLowercaseKeysAreRead() {
    let a = UUID()
    let transcript = DayTranscript(pieces: [a.uuidString.lowercased(): PieceTranscript(start: t0, text: "y")])
    #expect(DayTranscriptBook.recordings(of: transcript).map(\.id) == [a])
}

@Test fileprivate func holdoutSameStartIsOrderedByID() {
    let ids = [UUID(), UUID(), UUID()]
    var pieces: [String: PieceTranscript] = [:]
    for id in ids { pieces[id.uuidString] = PieceTranscript(start: t0, text: "z") }
    #expect(DayTranscriptBook.recordings(of: DayTranscript(pieces: pieces)).map(\.id) == ids.sorted { $0.uuidString < $1.uuidString })
}

@Test fileprivate func holdoutTheTextIsKeptAsSaved() {
    let a = UUID()
    let transcript = DayTranscript(pieces: [a.uuidString: PieceTranscript(start: t0, text: "[09:10] 行1\n[09:11] 行2")])
    #expect(DayTranscriptBook.recordings(of: transcript).first?.transcript == "[09:10] 行1\n[09:11] 行2")
}

@Test fileprivate func holdoutNothingGivesNothing() {
    #expect(DayTranscriptBook.recordings(of: DayTranscript()).isEmpty)
}
