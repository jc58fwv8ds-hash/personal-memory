// Local Factory 課題 pm-clean-05 の見える試験と隠し試験(HarnessTasks/pm-clean-05)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate let tokyoZone = TimeZone(identifier: "Asia/Tokyo")!
// 2027-01-15 10:00 and 10:10 in Tokyo.
fileprivate let ten = Date(timeIntervalSince1970: 1_799_974_800)
fileprivate func record(_ text: String, at start: Date, check: Bool = false) -> CleanPiece {
    CleanPiece(start: start, paragraphs: [CleanParagraph(time: "10:00", text: text, needsCheck: check)], model: "m", sourceDigest: "d")
}

@Test fileprivate func aPieceWithARecordReadsAsTheRecord() {
    let transcript = DayTranscript(pieces: ["a": PieceTranscript(start: ten, text: "[10:00] 話者1: こんにちわ")])
    let clean = DayClean(pieces: ["a": record("話者1: こんにちは。", at: ten, check: true)])
    #expect(DayCleanBook.readable(clean, transcript: transcript, timeZone: tokyoZone) == "[10:00] 話者1: こんにちは。 (要確認)")
}

@Test fileprivate func aPieceWithoutARecordReadsAsItsTranscript() {
    let transcript = DayTranscript(pieces: [
        "a": PieceTranscript(start: ten, text: "[10:00] 話者1: こんにちわ"),
        "b": PieceTranscript(start: ten.addingTimeInterval(600), text: "[10:10] 話者2: 養生テープは", edited: true),
    ])
    let clean = DayClean(pieces: ["a": record("話者1: こんにちは。", at: ten)])
    #expect(DayCleanBook.readable(clean, transcript: transcript, timeZone: tokyoZone)
            == "[10:00] 話者1: こんにちは。\n(清書なし・書き起こしのまま)\n[10:10] 話者2: 養生テープは")
}

@Test fileprivate func holdoutEmptyTranscriptsAndStrayRecordsAreLeftOut() {
    let transcript = DayTranscript(pieces: ["a": PieceTranscript(start: ten, text: "  \n")])
    let clean = DayClean(pieces: ["a": record("古い清書", at: ten), "z": record("区切りの無い清書", at: ten)])
    #expect(DayCleanBook.readable(clean, transcript: transcript, timeZone: tokyoZone) == "")
}

@Test fileprivate func holdoutARecordWithNoParagraphsIsNoRecord() {
    let transcript = DayTranscript(pieces: ["a": PieceTranscript(start: ten, text: "そうですね")])
    let clean = DayClean(pieces: ["a": CleanPiece(start: ten, paragraphs: [], model: "m", sourceDigest: "d")])
    #expect(DayCleanBook.readable(clean, transcript: transcript, timeZone: tokyoZone) == "(清書なし・書き起こしのまま)\n[10:00] そうですね")
}

@Test fileprivate func holdoutPiecesAreInTimeOrderNotKeyOrder() {
    let transcript = DayTranscript(pieces: [
        "a": PieceTranscript(start: ten.addingTimeInterval(600), text: "[10:10] あと"),
        "b": PieceTranscript(start: ten, text: "[10:00] さき"),
    ])
    let clean = DayClean(pieces: ["a": CleanPiece(start: ten.addingTimeInterval(600), paragraphs: [
        CleanParagraph(time: "10:10", text: "あと。", needsCheck: false), CleanParagraph(time: "10:11", text: "続き。", needsCheck: false)], model: "m", sourceDigest: "d")])
    #expect(DayCleanBook.readable(clean, transcript: transcript, timeZone: tokyoZone)
            == "(清書なし・書き起こしのまま)\n[10:00] さき\n[10:10] あと。\n[10:11] 続き。")
}
