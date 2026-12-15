// Local Factory 課題 pm-vad-01 の見える試験と隠し試験(HarnessTasks/pm-vad-01)。
import Testing
@testable import CalendarDomain
fileprivate func levels(_ loud: [Range<Int>], count: Int) -> [Float] {
    var l = Array(repeating: Float(-60), count: count)
    for r in loud { for i in r { l[i] = -30 } }
    return l
}

@Test fileprivate func loudRunsAreIslandsAndShortDipsAreBridged() {
    let l = levels([10..<20, 23..<30, 50..<60], count: 100)
    #expect(SpeechIslands.islands(levels: l, threshold: -45, bridgeFrames: 5) == [10..<30, 50..<60])
}

@Test fileprivate func paddedIslandsJoinWhenClose() {
    let l = levels([], count: 200)
    #expect(SpeechIslands.segments([10..<20, 30..<40, 150..<160], levels: l, padFrames: 6, joinGapFrames: 10, minFrames: 150, maxFrames: 300)
            == [4..<46, 144..<166])
}

@Test fileprivate func aLongSilenceAlwaysSplits() {
    let l = levels([], count: 400)
    #expect(SpeechIslands.segments([0..<50, 100..<150], levels: l, padFrames: 6, joinGapFrames: 10, minFrames: 150, maxFrames: 300)
            == [0..<56, 94..<156])
}

@Test fileprivate func holdoutAnIslandAtTheEndIsClosed() {
    #expect(SpeechIslands.islands(levels: levels([90..<100], count: 100), threshold: -45, bridgeFrames: 5) == [90..<100])
}

@Test fileprivate func holdoutADipLongerThanTheBridgeSplits() {
    let l = levels([0..<10, 16..<20], count: 30)
    // Frames 10-15 are quiet: six frames.
    #expect(SpeechIslands.islands(levels: l, threshold: -45, bridgeFrames: 6) == [0..<20])
    #expect(SpeechIslands.islands(levels: l, threshold: -45, bridgeFrames: 5) == [0..<10, 16..<20])
}

@Test fileprivate func holdoutBrokenLevelsAreNotSpeech() {
    var l = levels([], count: 10); l[3] = .nan; l[4] = .infinity; l[5] = -10
    #expect(SpeechIslands.islands(levels: l, threshold: -45, bridgeFrames: 0) == [5..<6])
}

@Test fileprivate func holdoutJoiningStopsAtTheMaximum() {
    let l = levels([], count: 1000)
    let parts = SpeechIslands.segments([0..<100, 105..<200, 205..<300, 305..<400], levels: l, padFrames: 0, joinGapFrames: 10, minFrames: 150, maxFrames: 300)
    #expect(parts == [0..<300, 305..<400])
}

@Test fileprivate func holdoutALongIslandIsCutAtItsValley() {
    var l = levels([0..<700], count: 700)
    l[220] = -50; l[480] = -55
    #expect(SpeechIslands.segments([0..<700], levels: l, padFrames: 0, joinGapFrames: 10, minFrames: 150, maxFrames: 300)
            == [0..<220, 220..<480, 480..<700])
}

@Test fileprivate func holdoutPaddingStaysInsideThePiece() {
    let l = levels([], count: 50)
    #expect(SpeechIslands.segments([0..<10, 45..<50], levels: l, padFrames: 6, joinGapFrames: 0, minFrames: 150, maxFrames: 300) == [0..<16, 39..<50])
}

@Test fileprivate func holdoutNothingGivesNothing() {
    #expect(SpeechIslands.islands(levels: [], threshold: -45, bridgeFrames: 5).isEmpty)
    #expect(SpeechIslands.segments([], levels: [], padFrames: 6, joinGapFrames: 10, minFrames: 150, maxFrames: 300).isEmpty)
}

@Test fileprivate func vadRegionsParseSpeechCppText() {
    let output = "/tmp/piece.wav\t76.866\t77.182\n/tmp/piece.wav\t424.898\t425.374\n"
    #expect(SpeechIslands.vadRegions(output, frames: 6000) == [768..<772, 4248..<4254])
}

@Test fileprivate func holdoutVadRegionsSkipBrokenLinesAndClampToThePiece() {
    let output = "noise\n/tmp/piece.wav\t599.95\t601.2\n/tmp/piece.wav\t10\t9\n/tmp/piece.wav\tx\t12\n"
    #expect(SpeechIslands.vadRegions(output, frames: 6000) == [5999..<6000])
    #expect(SpeechIslands.vadRegions("", frames: 6000).isEmpty)
}
