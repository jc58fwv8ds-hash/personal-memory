// Local Factory 課題 pm-speaker-01 の見える試験と隠し試験(HarnessTasks/pm-speaker-01)。
import Foundation
import Testing
@testable import CalendarDomain
@Test fileprivate func linesBecomeTurns() {
    let output = "/tmp/a.wav\t0.000\t4.800\t0\n/tmp/a.wav\t5.400\t11.300\t2\n"
    #expect(SpeakerTurns.parse(output) == [SpeakerTurns.Turn(start: 0, end: 4.8, speaker: 0), SpeakerTurns.Turn(start: 5.4, end: 11.3, speaker: 2)])
}

@Test fileprivate func theVoiceHeardLongestNamesThePart() {
    let turns = [SpeakerTurns.Turn(start: 0, end: 3, speaker: 0), SpeakerTurns.Turn(start: 2, end: 10, speaker: 1)]
    #expect(SpeakerTurns.speaker(from: 0, to: 6, in: turns) == 1)
    #expect(SpeakerTurns.speaker(from: 0, to: 2, in: turns) == 0)
}

@Test fileprivate func noTurnNoSpeaker() {
    #expect(SpeakerTurns.speaker(from: 0, to: 5, in: []) == nil)
}

@Test fileprivate func holdoutMalformedLinesAreSkipped() {
    let output = "speech.cpp 0.10.0\n/a.wav\t1.0\t2.0\n/a.wav\tx\t2.0\t0\n/a.wav\t3.0\t3.0\t1\n/a.wav\t5.0\t4.0\t1\n/a.wav\t6.0\t7.5\t-1\n/a.wav\t8.0\t9.0\t3\n/a.wav: 49.76 s of audio in 0.256 s, 42 segments of 3 speakers\n"
    #expect(SpeakerTurns.parse(output) == [SpeakerTurns.Turn(start: 8, end: 9, speaker: 3)])
}

@Test fileprivate func holdoutAFileNameWithSpacesStillParses() {
    #expect(SpeakerTurns.parse("/Users/x/Application Support/a b.wav\t1.5\t2.25\t1") == [SpeakerTurns.Turn(start: 1.5, end: 2.25, speaker: 1)])
}

@Test fileprivate func holdoutWindowsLineEndingsAndNoTrailingNewline() {
    #expect(SpeakerTurns.parse("a\t0\t1\t0\r\na\t1\t2\t1").count == 2)
}

@Test fileprivate func holdoutOverlapIsSummedPerSpeaker() {
    let turns = [SpeakerTurns.Turn(start: 0, end: 2, speaker: 0), SpeakerTurns.Turn(start: 2, end: 5, speaker: 1),
                 SpeakerTurns.Turn(start: 5, end: 7, speaker: 0)]
    // speaker 0: 2 + 2 = 4 s, speaker 1: 3 s
    #expect(SpeakerTurns.speaker(from: 0, to: 7, in: turns) == 0)
}

@Test fileprivate func holdoutATieGoesToTheLowerNumber() {
    let turns = [SpeakerTurns.Turn(start: 0, end: 2, speaker: 2), SpeakerTurns.Turn(start: 2, end: 4, speaker: 1)]
    #expect(SpeakerTurns.speaker(from: 0, to: 4, in: turns) == 1)
}

@Test fileprivate func holdoutTouchingIsNotOverlapping() {
    let turns = [SpeakerTurns.Turn(start: 0, end: 2, speaker: 0)]
    #expect(SpeakerTurns.speaker(from: 2, to: 4, in: turns) == nil)
}

@Test fileprivate func holdoutAnEmptyOrBrokenRangeHasNoSpeaker() {
    let turns = [SpeakerTurns.Turn(start: 0, end: 10, speaker: 0)]
    #expect(SpeakerTurns.speaker(from: 5, to: 5, in: turns) == nil)
    #expect(SpeakerTurns.speaker(from: 6, to: 4, in: turns) == nil)
    #expect(SpeakerTurns.speaker(from: .nan, to: 4, in: turns) == nil)
}
