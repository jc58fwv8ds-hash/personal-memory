// Local Factory 課題 pm-kanji-01 の見える試験と隠し試験(HarnessTasks/pm-kanji-01)。
import Foundation
import Testing
@testable import CalendarDomain
@Test fileprivate func positionalNumeralsBecomeDigits() {
    #expect(KanjiNumerals.normalize("三千八百本と七百八十本") == "3800本と780本")
}

@Test fileprivate func digitByDigitWhenThereIsNoUnit() {
    #expect(KanjiNumerals.normalize("二〇二六年") == "2026年")
}

@Test fileprivate func aRecordedNumberWrittenInKanjiIsNotMarked() throws {
    let result = try CleanTranscriptDecoder.decode(Data(#"{"paragraphs":[{"time":"10:00","text":"合計3800本"}]}"#.utf8),
                                                   sources: ["[10:00] 合計三千八百本ぐらい"])
    #expect(result.first?.needsCheck == false)
}

@Test fileprivate func holdoutTensAndManAreRead() {
    #expect(KanjiNumerals.normalize("十") == "10")
    #expect(KanjiNumerals.normalize("二十一") == "21")
    #expect(KanjiNumerals.normalize("百五") == "105")
    #expect(KanjiNumerals.normalize("一万二千") == "12000")
    #expect(KanjiNumerals.normalize("三万") == "30000")
    #expect(KanjiNumerals.normalize("千") == "1000")
}

@Test fileprivate func holdoutZeroCharacters() {
    #expect(KanjiNumerals.normalize("〇") == "0")
    #expect(KanjiNumerals.normalize("零") == "0")
}

@Test fileprivate func holdoutOtherTextIsUntouched() {
    #expect(KanjiNumerals.normalize("在庫は3800本") == "在庫は3800本")
    #expect(KanjiNumerals.normalize("") == "")
}

@Test fileprivate func holdoutDigitsInTheRecordAreComparedAfterNormalizing() throws {
    let marked = try CleanTranscriptDecoder.decode(Data(#"{"paragraphs":[{"time":"10:00","text":"合計4000本"}]}"#.utf8),
                                                   sources: ["[10:00] 合計三千八百本ぐらい"])
    #expect(marked.first?.needsCheck == true)
    let kanjiInRecord = try CleanTranscriptDecoder.decode(Data(#"{"paragraphs":[{"time":"10:00","text":"合計三千八百本"}]}"#.utf8),
                                                          sources: ["[10:00] 合計3800本ぐらい"])
    #expect(kanjiInRecord.first?.needsCheck == false)
}

@Test fileprivate func holdoutTheShownTextIsNotConverted() throws {
    let result = try CleanTranscriptDecoder.decode(Data(#"{"paragraphs":[{"time":"10:00","text":"三つの山"}]}"#.utf8), sources: ["[10:00] 三つの山"])
    #expect(result.first?.text == "三つの山")
}

/// Added after the run (2026-10-28): the generated code read unit-less runs as one integer, losing leading zeros and
/// overflowing on long runs.
@Test fileprivate func holdoutUnitlessRunsKeepEveryDigit() {
    #expect(KanjiNumerals.normalize("〇九〇") == "090")
    #expect(KanjiNumerals.normalize(String(repeating: "九", count: 30)) == String(repeating: "9", count: 30))
}
