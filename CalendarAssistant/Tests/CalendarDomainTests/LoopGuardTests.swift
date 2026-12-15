import Testing
@testable import CalendarDomain

@Suite struct LoopGuardTests {
    @Test func detectsShingleLoop() {
        let text = "発送日は決まってますけど" + String(repeating: "12、", count: 60)
        #expect(LoopGuard.isLoop(text, durationSeconds: 12))
        #expect(LoopGuard.repetition(text) > 0.5)
    }
    @Test func detectsShortUnitLoop() {
        #expect(LoopGuard.isLoop(String(repeating: "ハ", count: 505), durationSeconds: 3.7))
        #expect(LoopGuard.isLoop("サグチキンにしました" + String(repeating: "やばい", count: 40), durationSeconds: 22.9))
    }
    @Test func normalSpeechIsNotLoop() {
        #expect(!LoopGuard.isLoop("中央区の立候補受付要領を確認して、明日までに提出します。", durationSeconds: 6))
        #expect(LoopGuard.repetition("今日は会議があって、資料を配って、質問に答えました。") == 0)
    }
    @Test func collapseKeepsPrefixAndTwoRepeats() {
        #expect(LoopGuard.collapsed("はい" + String(repeating: "もう、", count: 30)) == "はいもう、もう、")
        #expect(LoopGuard.collapsed("普通の文です。") == "普通の文です。")
    }
    @Test func splitAtQuietestMiddleFrame() {
        var levels = [Float](repeating: -20, count: 300)
        levels[150] = -60; levels[10] = -70
        #expect(LoopGuard.splitFrame(0..<300, levels: levels) == 150)
        #expect(LoopGuard.splitFrame(0..<10, levels: levels) == nil)
    }
}
