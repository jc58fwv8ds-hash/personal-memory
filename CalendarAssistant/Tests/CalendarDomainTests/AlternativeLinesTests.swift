// Local Factory 課題 pm-alt-02 の見える試験と隠し試験(HarnessTasks/pm-alt-02)。今までの TranscriptAssembler の試験は元のファイルのまま。
import Foundation
import Testing
@testable import CalendarDomain

fileprivate let tokyo = TimeZone(identifier: "Asia/Tokyo")!
/// 2026-10-27 11:24:52 in Tokyo.
fileprivate let piece = Date(timeIntervalSince1970: 1_793_067_892)

@Test fileprivate func theOtherHearingIsWrittenUnderItsLine() {
    let text = TranscriptAssembler.lines([
        .init(start: 122, end: 125, text: "業務スーパーでは逆に、あれだったんですか?", speaker: 0, alternative: "車庫にしてましたね"),
        .init(start: 130, end: 133, text: "正面倉庫ですね。", speaker: 0),
    ], pieceStart: piece, timeZone: tokyo)
    #expect(text == "[11:26] 話者1: 業務スーパーでは逆に、あれだったんですか?\n　↳ 別の聞き取り: 車庫にしてましたね\n[11:27] 話者1: 正面倉庫ですね。")
}

@Test fileprivate func aPhraseOnlyAnotherRecognizerHeardKeepsItsOwnLine() {
    let text = TranscriptAssembler.lines([
        .init(start: 100, end: 102, text: "はい。"),
        .init(start: 102.5, end: 104, text: " ", alternative: " 納品先もはい書きます "),
    ], pieceStart: piece, timeZone: tokyo)
    #expect(text == "[11:26] はい。\n[11:26] (別の聞き取りのみ) 納品先もはい書きます")
}


@Test fileprivate func holdoutJoinedPhrasesWriteTheirHearingsInOrderUnderTheJoinedLine() {
    let text = TranscriptAssembler.lines([
        .init(start: 10, end: 12, text: "一つ目。", alternative: "いち"),
        .init(start: 13, end: 15, text: "二つ目。"),
        .init(start: 16, end: 18, text: "三つ目。", alternative: "さん"),
    ], pieceStart: piece, timeZone: tokyo)
    #expect(text == "[11:25] 一つ目。二つ目。三つ目。\n　↳ 別の聞き取り: いち\n　↳ 別の聞き取り: さん")
}

@Test fileprivate func holdoutBlankHearingsAddNothingAndBlankPhrasesWithoutOneAreDropped() {
    let text = TranscriptAssembler.lines([
        .init(start: 10, end: 12, text: "はい。", alternative: "  \n"),
        .init(start: 40, end: 42, text: "", alternative: nil),
        .init(start: 44, end: 45, text: "", alternative: ""),
    ], pieceStart: piece, timeZone: tokyo)
    #expect(text == "[11:25] はい。")
}

@Test fileprivate func holdoutAnOnlyHeardLineNeverJoinsItsNeighbours() {
    let text = TranscriptAssembler.lines([
        .init(start: 10, end: 12, text: "", speaker: 1, alternative: "あいうえお"),
        .init(start: 12.5, end: 14, text: "かきく", speaker: 1),
        .init(start: 14.5, end: 15, text: "", speaker: 1, alternative: "さしすせそ"),
    ], pieceStart: piece, timeZone: tokyo)
    #expect(text == "[11:25] 話者2: (別の聞き取りのみ) あいうえお\n[11:25] 話者2: かきく\n[11:25] 話者2: (別の聞き取りのみ) さしすせそ")
}
