// Local Factory 課題 pm-alt-01 の見える試験と隠し試験(HarnessTasks/pm-alt-01)。
import Testing
@testable import CalendarDomain
// 2026-10-27 11:26:54: two voices; parakeet wrote one, Haas the other (the user heard 「車庫にしてましたね」).
@Test fileprivate func theOtherSpeakerBackedByAnotherRecognizerIsPicked() {
    let picked = AltHearing.pick(base: "業務スーパーでは逆に、あれだったんですか?",
                                 others: [("haas", "車庫にしてましたね"), ("qwen3", "あぜか車庫にしてほしい。イノシトウはじゃあ逆にあれだ。"),
                                          ("reazon", "逆にあれだな。")])
    #expect(picked?.model == "haas")
    #expect(picked?.text == "車庫にしてましたね")
}

@Test fileprivate func aSentenceOnlyOneRecognizerWroteIsNotPicked() {
    #expect(AltHearing.pick(base: "前回もこれ、車庫で。", others: [("haas", "前回もこれ車庫で。きょうは晴れです"), ("reazon", "前回もこれ、車庫で。")]) == nil)
}

@Test fileprivate func holdoutLettersDropSpacesAndMarksAfterNFKC() {
    #expect(AltHearing.letters(" ＡＢ、は い。「そう」…ー〜!？") == Array("ABはいそう"))
}

// 11:26:27: Haas and Qwen3 both wrote 「納品先も…書きます…車庫に」, which parakeet did not.
@Test fileprivate func holdoutTheHighestScoreWins() {
    let picked = AltHearing.pick(base: "ここまで納品先も書くんだっけ?",
                                 others: [("haas", " 納品先も書きます車庫に立って1枚で単価契約 "),
                                          ("qwen3", "そうですね。ここまで。はい。納品納品先も書くんだっけ？納品先もはい書きます。で、ええ、だ車庫に。わかりました。車庫に。はい。"),
                                          ("reazon", "")])
    #expect(picked?.model == "haas")
    #expect(picked?.text == "納品先も書きます車庫に立って1枚で単価契約")
}

@Test fileprivate func holdoutARunMustBeBackedByADifferentRecognizer() {
    #expect(AltHearing.pick(base: "ここ", others: [("a", "あいうえおあいうえお")]) == nil)
    let picked = AltHearing.pick(base: "ここ", others: [("a", "あいうえお"), ("b", "あいうえお")])
    #expect(picked?.model == "a")
}

@Test fileprivate func holdoutShortRunsDoNotCountUnlessAllowed() {
    let others: [(model: String, text: String)] = [("a", "はいあいう"), ("b", "あいう")]
    #expect(AltHearing.pick(base: "はい", others: others) == nil)
    #expect(AltHearing.pick(base: "はい", others: others, minRun: 3)?.model == "a")
}

@Test fileprivate func holdoutBackingNeedsSixTenthsOfTheRun() {
    // Run あいうえおか (6): "あいうX" shares 3 < 3.6; "あいうえ" shares 4 >= 3.6.
    #expect(AltHearing.pick(base: "はい", others: [("a", "はいあいうえおか"), ("b", "あいうX")]) == nil)
    #expect(AltHearing.pick(base: "はい", others: [("a", "はいあいうえおか"), ("b", "あいうえ")])?.model == "a")
}

@Test fileprivate func holdoutNothingWhenTheBaseHasItAll() {
    #expect(AltHearing.pick(base: "そしたらまあこれ聞こえた。", others: [("a", "そしたら、まあ これ"), ("b", "まあこれ聞こえた")]) == nil)
    #expect(AltHearing.pick(base: "はい", others: []) == nil)
}
