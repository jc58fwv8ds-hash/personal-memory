// Local Factory 課題 pm-prompt-01 の見える試験と隠し試験(HarnessTasks/pm-prompt-01)。
import Testing
@testable import CalendarDomain
@Test fileprivate func marksAndCheckNotesAreRemoved() {
    #expect(PromptContext.tail("[10:01] 在庫を数えた。\n[10:02] 3800本と見積もった。 (要確認)") == "在庫を数えた。3800本と見積もった。")
}

@Test fileprivate func aLongRecordKeepsItsEndFromASentenceStart() {
    let text = String(repeating: "あ", count: 190) + "。最後の文です。"
    #expect(PromptContext.tail(text, limit: 20) == "最後の文です。")
}

@Test fileprivate func emptyIsEmpty() {
    #expect(PromptContext.tail("") == "")
}

@Test fileprivate func holdoutWithoutASentenceEndTheLastCharactersAreKept() {
    #expect(PromptContext.tail("あいうえおかきくけこ", limit: 4) == "きくけこ")
}

@Test fileprivate func holdoutShortTextIsWhole() {
    #expect(PromptContext.tail("[10:01] 短い。", limit: 200) == "短い。")
}

@Test fileprivate func holdoutQuestionAndExclamationMarksEndSentences() {
    // The last 10 characters are "！次は何？これが最後"; the first sentence end in them is the "！".
    #expect(PromptContext.tail("前の話です！次は何？これが最後", limit: 10) == "次は何？これが最後")
}

@Test fileprivate func holdoutWhenTheOnlySentenceEndIsLastTheWindowIsKept() {
    #expect(PromptContext.tail("ああああああああ。", limit: 5) == "ああああ。")
}

@Test fileprivate func holdoutTooSmallLimitsAreOne() {
    #expect(PromptContext.tail("あいう", limit: 0) == "う")
}
