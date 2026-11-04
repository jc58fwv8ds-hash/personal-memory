// Local Factory 課題 pm-guard-01 の見える試験と隠し試験(HarnessTasks/pm-guard-01)。
import Testing
@testable import CalendarDomain
@Test fileprivate func aKnownPhraseLineIsLeftOutAndRecorded() {
    let result = HallucinationGuard.check("[10:01] 在庫を数えます\n[10:02] ご視聴ありがとうございました。")
    #expect(result.kept == "[10:01] 在庫を数えます")
    #expect(result.findings == [HallucinationGuard.Finding(line: 1, reason: .knownPhrase("ご視聴ありがとうございました"))])
}

@Test fileprivate func aRunIsShortenedToTwo() {
    let result = HallucinationGuard.check("[10:03] 電話があった,,,,,,,,,,")
    #expect(result.kept == "[10:03] 電話があった,,")
    #expect(result.findings == [HallucinationGuard.Finding(line: 0, reason: .repetition(","))])
}

@Test fileprivate func ordinaryTextIsUntouched() {
    let text = "[10:04] 来週の火曜日までに見積もりを送ります"
    #expect(HallucinationGuard.check(text) == (text, []))
}

@Test fileprivate func holdoutAPhraseInsideRealSpeechIsKept() {
    let text = "[10:05] 昨日の動画の最後に「ご視聴ありがとうございました」と出ていたけど、あれは要らないと思う"
    #expect(HallucinationGuard.check(text).kept == text)
    #expect(HallucinationGuard.check(text).findings.isEmpty)
}

@Test fileprivate func holdoutPunctuationAndSpacesAroundThePhraseDoNotMatter() {
    let result = HallucinationGuard.check("[10:06] 「ご視聴ありがとうございました！」 ")
    #expect(result.kept == "")
    #expect(result.findings.count == 1)
}

@Test fileprivate func holdoutExtraPhrasesAreUsed() {
    let result = HallucinationGuard.check("[10:07] ご覧の皆さん\n[10:07] 仮置き場へ", extraPhrases: ["ご覧の皆さん"])
    #expect(result.kept == "[10:07] 仮置き場へ")
    #expect(result.findings == [HallucinationGuard.Finding(line: 0, reason: .knownPhrase("ご覧の皆さん"))])
}

@Test fileprivate func holdoutMultiCharacterRunsAreShortened() {
    #expect(HallucinationGuard.check("はいはいはいはいはいはい分かりました").kept == "はいはい分かりました")
    #expect(HallucinationGuard.check("はいはいはいはいはい分かりました").kept == "はいはいはいはいはい分かりました")
}

@Test fileprivate func holdoutLinesWithoutMarksWork() {
    #expect(HallucinationGuard.check("ご視聴ありがとうございました\n本題です").kept == "本題です")
}

@Test fileprivate func holdoutEmptyStaysEmpty() {
    #expect(HallucinationGuard.check("") == ("", []))
}
