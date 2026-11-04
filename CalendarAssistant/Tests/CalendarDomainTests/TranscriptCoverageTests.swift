// Local Factory 課題 pm-asr-02 の見える試験と隠し試験(HarnessTasks/pm-asr-02)。
import Testing
@testable import CalendarDomain
@Test fileprivate func loudSecondsAreSpeech() {
    #expect(TranscriptCoverage.speechSeconds(levels: [-60, -30, -45, -20, -44.9], threshold: -45) == 4)
}

@Test fileprivate func marksAndSpacesAreNotCounted() {
    #expect(TranscriptCoverage.characters(in: "[08:45] おはよう。\n[08:46] 今日は 晴れ") == 10)
}

@Test fileprivate func tooFewCharactersForTheSpeechIsSuspect() {
    #expect(TranscriptCoverage.assess(speechSeconds: 300, characters: 8) == .suspect(expectedAtLeast: 400))
    #expect(TranscriptCoverage.assess(speechSeconds: 300, characters: 541) == .complete)
}

@Test fileprivate func holdoutUnder20SecondsOfSpeechIsQuiet() {
    #expect(TranscriptCoverage.assess(speechSeconds: 19, characters: 0) == .quiet)
    #expect(TranscriptCoverage.assess(speechSeconds: 20, characters: 0) == .suspect(expectedAtLeast: 26))
}

@Test fileprivate func holdoutExactlyTheExpectedAmountIsComplete() {
    #expect(TranscriptCoverage.assess(speechSeconds: 60, characters: 80) == .complete)
    #expect(TranscriptCoverage.assess(speechSeconds: 60, characters: 79) == .suspect(expectedAtLeast: 80))
}

@Test fileprivate func holdoutBrokenLevelsAreNotSpeech() {
    #expect(TranscriptCoverage.speechSeconds(levels: [.nan, .infinity, -.infinity, -10], threshold: -45) == 1)
}

@Test fileprivate func holdoutNegativeInputsCountAsZero() {
    #expect(TranscriptCoverage.assess(speechSeconds: -5, characters: -3) == .quiet)
    #expect(TranscriptCoverage.assess(speechSeconds: 600, characters: -3) == .suspect(expectedAtLeast: 800))
}

@Test fileprivate func holdoutOnlyTheLeadingMarkOfEachLineIsRemoved() {
    #expect(TranscriptCoverage.characters(in: "[08:45] 会議は[09:00]から\n\n  ") == 12)
    #expect(TranscriptCoverage.characters(in: "") == 0)
    #expect(TranscriptCoverage.characters(in: "[8:45] x") == 7)
}
