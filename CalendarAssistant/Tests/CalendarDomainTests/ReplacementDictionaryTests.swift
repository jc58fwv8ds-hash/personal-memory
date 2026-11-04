// Local Factory 課題 pm-dict-01 の見える試験と隠し試験(HarnessTasks/pm-dict-01)。
import Testing
@testable import CalendarDomain
@Test fileprivate func namesAreReplaced() {
    let result = ReplacementDictionary.apply("[10:01] 仮オケ場に置く", [Replacement(from: "仮オケ場", to: "仮置き場")])
    #expect(result == ("[10:01] 仮置き場に置く", 1))
}

@Test fileprivate func theLongestMatchWins() {
    let entries = [Replacement(from: "アルハ", to: "X"), Replacement(from: "アルハ修業", to: "R8集計")]
    #expect(ReplacementDictionary.apply("アルハ修業を参考に", entries) == ("R8集計を参考に", 1))
}

@Test fileprivate func noEntriesChangeNothing() {
    #expect(ReplacementDictionary.apply("そのまま", []) == ("そのまま", 0))
}

@Test fileprivate func holdoutTimeMarksAreNeverReplaced() {
    #expect(ReplacementDictionary.apply("[10:01] 10本\n[10:02] 10", [Replacement(from: "10", to: "十")]) == ("[10:01] 十本\n[10:02] 十", 2))
}

@Test fileprivate func holdoutReplacedTextIsNotReplacedAgain() {
    #expect(ReplacementDictionary.apply("ab", [Replacement(from: "a", to: "b"), Replacement(from: "b", to: "c")]) == ("bc", 2))
}

@Test fileprivate func holdoutEmptyAndSameEntriesAreIgnored() {
    #expect(ReplacementDictionary.apply("abc", [Replacement(from: "", to: "x"), Replacement(from: "b", to: "b")]) == ("abc", 0))
}

@Test fileprivate func holdoutEqualLengthsUseTheEarlierEntry() {
    #expect(ReplacementDictionary.apply("田中", [Replacement(from: "田中", to: "田中さん"), Replacement(from: "田中", to: "砂糖")]) == ("田中さん", 1))
}

@Test fileprivate func holdoutEveryOccurrenceIsCounted() {
    #expect(ReplacementDictionary.apply("仮オケ場と仮オケ場", [Replacement(from: "仮オケ場", to: "仮置き場")]).count == 2)
}

@Test fileprivate func holdoutAMarkLikeTextInsideALineIsReplaced() {
    #expect(ReplacementDictionary.apply("会議は[10:00] から", [Replacement(from: "10", to: "十")]).text == "会議は[十:00] から")
}

/// Added after the run (2026-10-28): the generated code needed nine characters to see a mark, so a line that is only
/// "[10:01] " had its time replaced.
@Test fileprivate func holdoutALineThatIsOnlyAMarkIsKept() {
    #expect(ReplacementDictionary.apply("[10:01] ", [Replacement(from: "10", to: "十")]) == ("[10:01] ", 0))
}
