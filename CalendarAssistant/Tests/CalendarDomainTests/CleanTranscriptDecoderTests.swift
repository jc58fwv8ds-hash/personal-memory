// Local Factory 課題 pm-clean-01 の見える試験と隠し試験(HarnessTasks/pm-clean-01)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate let apple = "[11:14] 在庫数は概算で3800本ぐらいが今入っている\n[11:16] 必要数は2205本だった"
fileprivate let kotoba = "R5統一時点と同等の500本にするのか"

fileprivate func decode(_ json: String, _ sources: [String] = [apple, kotoba]) throws -> [CleanParagraph] {
    try CleanTranscriptDecoder.decode(Data(json.utf8), sources: sources)
}

@Test fileprivate func paragraphsAreReadInOrder() throws {
    let result = try decode(#"{"paragraphs":[{"time":"11:14","text":"在庫は約3800本。"},{"time":"11:16","text":"必要数は2205本、R5は500本。"}]}"#)
    #expect(result == [CleanParagraph(time: "11:14", text: "在庫は約3800本。", needsCheck: false),
                       CleanParagraph(time: "11:16", text: "必要数は2205本、R5は500本。", needsCheck: false)])
}

@Test fileprivate func aNumberNotHeardIsMarked() throws {
    let result = try decode(#"{"paragraphs":[{"time":"11:15","text":"在庫は4000本。"}]}"#)
    #expect(result == [CleanParagraph(time: "11:15", text: "在庫は4000本。", needsCheck: true)])
}

@Test fileprivate func notJSONIsInvalid() {
    #expect(throws: CleanTranscriptDecoder.InvalidAnswer.self) { try decode("整えました") }
}

@Test fileprivate func holdoutTimesOutsideThePieceAreDropped() throws {
    let result = try decode(#"{"paragraphs":[{"time":"11:13","text":"a"},{"time":"11:14","text":"b"},{"time":"11:16","text":"c"},{"time":"11:17","text":"d"},{"time":"1:15","text":"e"},{"time":"11:60","text":"f"},{"time":11,"text":"g"}]}"#)
    #expect(result.map(\.text) == ["b", "c"])
}

@Test fileprivate func holdoutWithoutTimeMarksAnyValidTimeIsAccepted() throws {
    let result = try decode(#"{"paragraphs":[{"time":"23:59","text":"x"},{"time":"24:00","text":"y"}]}"#, ["マークなし"])
    #expect(result.map(\.text) == ["x"])
}

@Test fileprivate func holdoutAQuestionMarkFlagsTheParagraph() throws {
    #expect(try decode(#"{"paragraphs":[{"time":"11:14","text":"ブルーシート[?]を敷いた"}]}"#).first?.needsCheck == true)
}

@Test fileprivate func holdoutFullWidthDigitsAreNumbersToo() throws {
    #expect(try decode(#"{"paragraphs":[{"time":"11:14","text":"３８００本"}]}"#).first?.needsCheck == false)
    #expect(try decode(#"{"paragraphs":[{"time":"11:14","text":"７７本"}]}"#).first?.needsCheck == true)
}

@Test fileprivate func holdoutEveryNumberMustBeHeard() throws {
    #expect(try decode(#"{"paragraphs":[{"time":"11:14","text":"3800本と9本"}]}"#).first?.needsCheck == true)
    #expect(try decode(#"{"paragraphs":[{"time":"11:14","text":"在庫なし"}]}"#).first?.needsCheck == false)
}

@Test fileprivate func holdoutEmptyOrTooLongTextIsDropped() throws {
    let long = String(repeating: "あ", count: 2001)
    let result = try decode(#"{"paragraphs":[{"time":"11:14","text":"  "},{"time":"11:14","text":"\#(long)"},{"time":"11:14","text":" 残る \n"},"x"]}"#)
    #expect(result.map(\.text) == ["残る"])
}

@Test fileprivate func holdoutTooManyOrTooLargeIsInvalid() {
    let many = (0..<41).map { _ in #"{"time":"11:14","text":"a"}"# }.joined(separator: ",")
    #expect(throws: CleanTranscriptDecoder.InvalidAnswer.self) { try decode(#"{"paragraphs":["# + many + "]}") }
    #expect(throws: CleanTranscriptDecoder.InvalidAnswer.self) { try decode(#"{"items":[]}"#) }
    let big = #"{"paragraphs":[],"pad":""# + String(repeating: "x", count: 70_000) + #""}"#
    #expect(throws: CleanTranscriptDecoder.InvalidAnswer.self) { try decode(big) }
}

/// Added after the run (2026-10-28): kanji numerals are words, not numbers the transcripts must contain.
@Test fileprivate func holdoutKanjiNumeralsAreNotChecked() throws {
    #expect(try decode(#"{"paragraphs":[{"time":"11:14","text":"三つの山に分けた"}]}"#).first?.needsCheck == false)
}
