import Foundation

/// How much to raise a part of a piece before transcribing it (2026-10-28). The Watch records quietly (peaks around
/// -16 to -33 dBFS); raising each part to a peak of 0.7 improved recognition (CER 3.8% to 3.3%, 1820 to 1924
/// characters on a real piece). The raise is capped so silence and hiss are not blown up.
public enum LoudnessNormalizer {
    /// The factor to multiply every sample by.
    public static func gain(peak: Float, targetPeak: Float = 0.7, maxGainDecibels: Float = 30) -> Float {
        guard peak.isFinite, targetPeak.isFinite, peak > 0, targetPeak > 0 else { return 1 }
        let cap = pow(10, max(0, maxGainDecibels) / 20)
        return min(targetPeak / peak, cap)
    }
}
