// Local Factory 課題 pm-asr-01 の見える試験と隠し試験(HarnessTasks/pm-asr-01)。
import Foundation
import Testing
@testable import CalendarDomain
typealias Phrase = TranscriptAssembler.Phrase
fileprivate let tokyo = TimeZone(identifier: "Asia/Tokyo")!
/// 2026-10-27 08:45:00 in Tokyo.
fileprivate let pieceStart = Date(timeIntervalSince1970: 1_793_058_300)

@Test fileprivate func phrasesCloseTogetherInOneMinuteShareALine() {
    let text = TranscriptAssembler.lines([Phrase(start: 2, end: 5, text: "おはよう。"), Phrase(start: 6, end: 9, text: "今日は晴れ。")],
                                          pieceStart: pieceStart, timeZone: tokyo)
    #expect(text == "[08:45] おはよう。今日は晴れ。")
}

@Test fileprivate func aNewMinuteStartsANewLine() {
    let text = TranscriptAssembler.lines([Phrase(start: 50, end: 59, text: "一つ目"), Phrase(start: 61, end: 70, text: "二つ目")],
                                          pieceStart: pieceStart, timeZone: tokyo)
    #expect(text == "[08:45] 一つ目\n[08:46] 二つ目")
}

@Test fileprivate func aPauseStartsANewLineWithItsOwnTime() {
    let text = TranscriptAssembler.lines([Phrase(start: 0, end: 4, text: "あ"), Phrase(start: 190, end: 195, text: "い")],
                                          pieceStart: pieceStart, timeZone: tokyo)
    #expect(text == "[08:45] あ\n[08:48] い")
}

@Test fileprivate func holdoutTheMinuteOfTheStartDecides() {
    // 59.5 s is 08:45:59.5 and 60.5 s is 08:46:00.5: same pause-free run, but a new minute.
    let text = TranscriptAssembler.lines([Phrase(start: 58, end: 59.5, text: "a"), Phrase(start: 60.5, end: 62, text: "b")],
                                          pieceStart: pieceStart, timeZone: tokyo)
    #expect(text == "[08:45] a\n[08:46] b")
}

@Test fileprivate func holdoutAPauseOfExactlyThreeSecondsSplits() {
    let split = TranscriptAssembler.lines([Phrase(start: 0, end: 2, text: "a"), Phrase(start: 5, end: 6, text: "b")], pieceStart: pieceStart, timeZone: tokyo)
    let kept = TranscriptAssembler.lines([Phrase(start: 0, end: 2, text: "a"), Phrase(start: 4.9, end: 6, text: "b")], pieceStart: pieceStart, timeZone: tokyo)
    #expect(split == "[08:45] a\n[08:45] b")
    #expect(kept == "[08:45] ab")
}

@Test fileprivate func holdoutOrderIsByStartAndTiesKeepTheGivenOrder() {
    let text = TranscriptAssembler.lines([Phrase(start: 10, end: 11, text: "後"), Phrase(start: 1, end: 2, text: "前"), Phrase(start: 1, end: 3, text: "同時")],
                                          pieceStart: pieceStart, timeZone: tokyo)
    #expect(text == "[08:45] 前同時\n[08:45] 後")
}

@Test fileprivate func holdoutEmptyPhrasesAreSkippedAndTextIsTrimmed() {
    let text = TranscriptAssembler.lines([Phrase(start: 0, end: 1, text: "  "), Phrase(start: 1, end: 2, text: " はい \n")],
                                          pieceStart: pieceStart, timeZone: tokyo)
    #expect(text == "[08:45] はい")
}

@Test fileprivate func holdoutBrokenTimesAreSkippedAndNegativeIsTheStart() {
    let text = TranscriptAssembler.lines([Phrase(start: .nan, end: 1, text: "x"), Phrase(start: -3, end: 1, text: "y")],
                                          pieceStart: pieceStart, timeZone: tokyo)
    #expect(text == "[08:45] y")
}

@Test fileprivate func holdoutNothingHeardIsEmpty() {
    #expect(TranscriptAssembler.lines([], pieceStart: pieceStart, timeZone: tokyo) == "")
}

@Test fileprivate func holdoutTheTimeZoneIsUsed() {
    #expect(TranscriptAssembler.lines([Phrase(start: 0, end: 1, text: "z")], pieceStart: pieceStart, timeZone: TimeZone(identifier: "UTC")!) == "[23:45] z")
}

/// Added after the run (2026-10-27): the generated code compared each phrase with items[line count - 1], which is not
/// the previous phrase once two phrases share a line.
@Test fileprivate func holdoutAfterAJoinThePreviousPhraseDecides() {
    let text = TranscriptAssembler.lines([Phrase(start: 0, end: 1, text: "a"), Phrase(start: 1.5, end: 20, text: "b"),
                                          Phrase(start: 21, end: 22, text: "c")], pieceStart: pieceStart, timeZone: tokyo)
    #expect(text == "[08:45] abc")
}
