// Local Factory 課題 pm-asr-05 の見える試験と隠し試験(HarnessTasks/pm-asr-05)。
import Testing
@testable import CalendarDomain
@Test fileprivate func aQuietPartIsRaisedToTheTarget() {
    #expect(abs(LoudnessNormalizer.gain(peak: 0.07) - 10) < 0.001)
}

@Test fileprivate func theRaiseIsCapped() {
    #expect(abs(LoudnessNormalizer.gain(peak: 0.0001) - 31.6228) < 0.01)
}

@Test fileprivate func nothingToMeasureLeavesItAlone() {
    #expect(LoudnessNormalizer.gain(peak: 0) == 1)
}

@Test fileprivate func holdoutALoudPartIsLoweredToTheTarget() {
    #expect(abs(LoudnessNormalizer.gain(peak: 1.4) - 0.5) < 0.0001)
}

@Test fileprivate func holdoutBrokenPeaksLeaveItAlone() {
    #expect(LoudnessNormalizer.gain(peak: .nan) == 1)
    #expect(LoudnessNormalizer.gain(peak: .infinity) == 1)
    #expect(LoudnessNormalizer.gain(peak: -0.5) == 1)
}

@Test fileprivate func holdoutCustomTargetAndCap() {
    #expect(abs(LoudnessNormalizer.gain(peak: 0.01, targetPeak: 0.5, maxGainDecibels: 20) - 10) < 0.001)
    #expect(abs(LoudnessNormalizer.gain(peak: 0.1, targetPeak: 0.5, maxGainDecibels: 20) - 5) < 0.001)
}

@Test fileprivate func holdoutANegativeCapMeansNoRaise() {
    #expect(LoudnessNormalizer.gain(peak: 0.1, maxGainDecibels: -6) == 1)
}

@Test fileprivate func holdoutABrokenTargetLeavesItAlone() {
    #expect(LoudnessNormalizer.gain(peak: 0.1, targetPeak: 0) == 1)
    #expect(LoudnessNormalizer.gain(peak: 0.1, targetPeak: .nan) == 1)
}
