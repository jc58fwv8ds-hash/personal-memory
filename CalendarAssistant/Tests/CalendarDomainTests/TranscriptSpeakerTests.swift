// Local Factory 課題 pm-speaker-02 の見える試験と隠し試験(HarnessTasks/pm-speaker-02)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate let speakerStart = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 08:00 UTC
fileprivate let utc = TimeZone(identifier: "UTC")!

@Test fileprivate func eachLineNamesItsSpeaker() {
    let text = TranscriptAssembler.lines([.init(start: 0, end: 2, text: "おはよう", speaker: 0),
                                          .init(start: 2.5, end: 4, text: "おはようございます", speaker: 1)], pieceStart: speakerStart, timeZone: utc)
    #expect(text == "[08:00] 話者1: おはよう\n[08:00] 話者2: おはようございます")
}

@Test fileprivate func theSameSpeakerStillJoins() {
    let text = TranscriptAssembler.lines([.init(start: 0, end: 2, text: "今日は", speaker: 1),
                                          .init(start: 2.5, end: 4, text: "晴れ", speaker: 1)], pieceStart: speakerStart, timeZone: utc)
    #expect(text == "[08:00] 話者2: 今日は晴れ")
}

@Test fileprivate func withoutSpeakersNothingChanges() {
    let text = TranscriptAssembler.lines([.init(start: 0, end: 2, text: "今日は"), .init(start: 2.5, end: 4, text: "晴れ")],
                                         pieceStart: speakerStart, timeZone: utc)
    #expect(text == "[08:00] 今日は晴れ")
}

@Test fileprivate func holdoutAKnownAndAnUnknownSpeakerDoNotJoin() {
    let text = TranscriptAssembler.lines([.init(start: 0, end: 2, text: "あ", speaker: 0), .init(start: 2.5, end: 4, text: "い")],
                                         pieceStart: speakerStart, timeZone: utc)
    #expect(text == "[08:00] 話者1: あ\n[08:00] い")
}

@Test fileprivate func holdoutTheJoinComparesWithThePreviousPhrase() {
    let text = TranscriptAssembler.lines([.init(start: 0, end: 1, text: "a", speaker: 0), .init(start: 1.5, end: 2, text: "b", speaker: 0),
                                          .init(start: 2.5, end: 3, text: "c", speaker: 1), .init(start: 3.5, end: 4, text: "d", speaker: 0)],
                                         pieceStart: speakerStart, timeZone: utc)
    #expect(text == "[08:00] 話者1: ab\n[08:00] 話者2: c\n[08:00] 話者1: d")
}

@Test fileprivate func holdoutSortingKeepsEachPhrasesSpeaker() {
    let text = TranscriptAssembler.lines([.init(start: 70, end: 72, text: "後", speaker: 2), .init(start: 0, end: 2, text: "先", speaker: 0)],
                                         pieceStart: speakerStart, timeZone: utc)
    #expect(text == "[08:00] 話者1: 先\n[08:01] 話者3: 後")
}

@Test fileprivate func holdoutAPauseStillStartsANewLineForTheSameSpeaker() {
    let text = TranscriptAssembler.lines([.init(start: 0, end: 1, text: "a", speaker: 0), .init(start: 10, end: 11, text: "b", speaker: 0)],
                                         pieceStart: speakerStart, timeZone: utc)
    #expect(text == "[08:00] 話者1: a\n[08:00] 話者1: b")
}

@Test fileprivate func holdoutEmptyTextIsDroppedWithItsSpeaker() {
    let text = TranscriptAssembler.lines([.init(start: 0, end: 1, text: "  ", speaker: 3), .init(start: 1.5, end: 2, text: "x", speaker: 0)],
                                         pieceStart: speakerStart, timeZone: utc)
    #expect(text == "[08:00] 話者1: x")
}
