// Local Factory 課題 pm-clean-04 の見える試験と隠し試験(HarnessTasks/pm-clean-04)。
import Testing
@testable import CalendarDomain
@Test fileprivate func aShortPieceIsOneBatchUnchanged() {
    let batches = CleanBatches.split(primary: "[10:00] あ\n[10:01] い", second: "[10:00] ア", maxCharacters: 100)
    #expect(batches == [CleanBatches.Batch(primary: "[10:00] あ\n[10:01] い", second: "[10:00] ア")])
}

@Test fileprivate func aLongPieceIsCutWhereTheMinuteChanges() {
    let primary = "[10:00] 一二三四五六七八九十\n[10:00] 一二三四五六七八九十\n[10:01] 一二三四五六七八九十\n[10:02] 一二三"
    let second = "[10:00] 一\n[10:01] 二\n[10:02] 三"
    let batches = CleanBatches.split(primary: primary, second: second, maxCharacters: 40)
    #expect(batches == [
        CleanBatches.Batch(primary: "[10:00] 一二三四五六七八九十\n[10:00] 一二三四五六七八九十", second: "[10:00] 一"),
        CleanBatches.Batch(primary: "[10:01] 一二三四五六七八九十\n[10:02] 一二三", second: "[10:01] 二\n[10:02] 三"),
    ])
}

@Test fileprivate func holdoutOneMinuteIsNeverCut() {
    let primary = "[10:00] 一二三四五六七八九十\n[10:00] 一二三四五六七八九十\n[10:00] 一二三四五六七八九十"
    #expect(CleanBatches.split(primary: primary, second: "", maxCharacters: 20).count == 1)
}

@Test fileprivate func holdoutLinesWithoutTimeFollowTheirLine() {
    let primary = "[10:00] 一二三四五六七八九十\n続き\n[10:05] 一二三四五六七八九十"
    let second = "前置き\n[09:59] 早い\n[10:03] 間\n続く"
    let batches = CleanBatches.split(primary: primary, second: second, maxCharacters: 25)
    #expect(batches == [
        CleanBatches.Batch(primary: "[10:00] 一二三四五六七八九十\n続き", second: "前置き\n[09:59] 早い\n[10:03] 間\n続く"),
        CleanBatches.Batch(primary: "[10:05] 一二三四五六七八九十", second: ""),
    ])
}

@Test fileprivate func holdoutEmptyLinesAreDroppedWhenCut() {
    let primary = "[10:00] 一二三四五六七八九十\n\n[10:01] 一二三四五六七八九十"
    #expect(CleanBatches.split(primary: primary, second: "\n[10:01] 二\n", maxCharacters: 20) == [
        CleanBatches.Batch(primary: "[10:00] 一二三四五六七八九十", second: ""),
        CleanBatches.Batch(primary: "[10:01] 一二三四五六七八九十", second: "[10:01] 二"),
    ])
}
