import Foundation

/// Where to cut a piece before transcribing it (2026-10-27). Fed a whole 10-minute piece, the recognizer works in about
/// 60-second windows and lost words at their edges when talk ran on without a pause; cut at fixed 50 seconds, words were
/// split. Cutting at the quietest moment 30-50 seconds after the previous cut gave the fewest errors (CER 3.8% against
/// 18.0% whole and 7.4% for the old method) and the most text on real pieces.
public enum SilenceCuts {
    /// Cut positions in frames, starting with 0 and ending with `levels.count`.
    public static func cuts(levels: [Float], minFrames: Int, maxFrames: Int) -> [Int] {
        let minFrames = max(1, minFrames)
        let maxFrames = max(minFrames, maxFrames)
        guard !levels.isEmpty else { return [0] }
        var cuts = [0]
        while levels.count - cuts[cuts.count - 1] > maxFrames {
            let last = cuts[cuts.count - 1]
            let start = last + minFrames
            let end = min(levels.count - 1, last + maxFrames)
            var best = -1
            for i in start...end {
                let v = levels[i]
                if v.isNaN || v == .infinity { continue }
                if best == -1 || v < levels[best] { best = i }
            }
            cuts.append(best == -1 ? start : best)
        }
        cuts.append(levels.count)
        return cuts
    }
}
