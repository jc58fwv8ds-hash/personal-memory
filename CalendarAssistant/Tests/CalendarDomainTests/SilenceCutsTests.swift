// Local Factory 課題 pm-asr-04 の見える試験と隠し試験(HarnessTasks/pm-asr-04)。
import Testing
@testable import CalendarDomain
@Test fileprivate func aShortPieceIsNotCut() {
    #expect(SilenceCuts.cuts(levels: Array(repeating: -40, count: 400), minFrames: 300, maxFrames: 500) == [0, 400])
}

@Test fileprivate func theCutIsAtTheQuietestFrameInTheWindow() {
    var levels = Array(repeating: Float(-30), count: 800)
    levels[350] = -70
    levels[420] = -60
    #expect(SilenceCuts.cuts(levels: levels, minFrames: 300, maxFrames: 500) == [0, 350, 800])
}

@Test fileprivate func nothingToCut() {
    #expect(SilenceCuts.cuts(levels: [], minFrames: 300, maxFrames: 500) == [0])
}

@Test fileprivate func holdoutExactlyMaxIsNotCut() {
    #expect(SilenceCuts.cuts(levels: Array(repeating: -40, count: 500), minFrames: 300, maxFrames: 500) == [0, 500])
}

@Test fileprivate func holdoutNoSilenceCutsAtTheFirstOfTheEqualLevels() {
    #expect(SilenceCuts.cuts(levels: Array(repeating: -40, count: 1200), minFrames: 300, maxFrames: 500) == [0, 300, 600, 900, 1200])
}

@Test fileprivate func holdoutTheWindowNeverPassesTheEnd() {
    var levels = Array(repeating: Float(-30), count: 520)
    levels[519] = -90
    #expect(SilenceCuts.cuts(levels: levels, minFrames: 300, maxFrames: 500) == [0, 500, 520] || SilenceCuts.cuts(levels: levels, minFrames: 300, maxFrames: 500) == [0, 300, 520])
    levels[519] = -30; levels[310] = -90
    #expect(SilenceCuts.cuts(levels: levels, minFrames: 300, maxFrames: 500) == [0, 310, 520])
}

@Test fileprivate func holdoutBrokenLevelsAreNeverTheQuietest() {
    var levels = Array(repeating: Float(-40), count: 800)
    levels[320] = .nan
    levels[330] = -50
    #expect(SilenceCuts.cuts(levels: levels, minFrames: 300, maxFrames: 500) == [0, 330, 800])
    levels[340] = -.infinity
    #expect(SilenceCuts.cuts(levels: levels, minFrames: 300, maxFrames: 500) == [0, 340, 800])
}

@Test fileprivate func holdoutBadLimitsAreMadeUsable() {
    #expect(SilenceCuts.cuts(levels: Array(repeating: -40, count: 5), minFrames: 0, maxFrames: 0) == [0, 1, 2, 3, 4, 5])
    #expect(SilenceCuts.cuts(levels: Array(repeating: -40, count: 10), minFrames: 6, maxFrames: 4) == [0, 6, 10])
}

@Test fileprivate func holdoutEveryPartIsWithinTheLimits() {
    let levels = (0..<6000).map { Float(-30 - ($0 * 7919 % 40)) }
    let cuts = SilenceCuts.cuts(levels: levels, minFrames: 300, maxFrames: 500)
    #expect(cuts.first == 0 && cuts.last == 6000)
    for (a, b) in zip(cuts, cuts.dropFirst().dropLast()) { #expect(b - a >= 300 && b - a <= 500) }
}
