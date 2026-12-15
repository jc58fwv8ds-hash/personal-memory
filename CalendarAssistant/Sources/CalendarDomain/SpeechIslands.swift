import Foundation

/// Where to cut a piece before transcribing it, from where people speak (2026-10-28). Cutting only at the quietest
/// moment every 30-50 s left long silences inside a part, and the recognizer dropped what followed them (a synthetic
/// conversation with a television underneath: 24.0% CER). Speech islands, padded, joined up to about 30 s and cut at
/// valleys when longer (WhisperX), gave 13.8% and kept 3.3% on continuous reading. Islands can come from the level
/// (`islands`) or from a voice detector such as Silero VAD.
public enum SpeechIslands {
    /// Speech regions from speech.cpp's `vad --format text` (one "FILE<TAB>START<TAB>END" line per region, seconds)
    /// as 100 ms frames, kept within `frames`. Lines that do not parse are skipped (2026-12-15).
    public static func vadRegions(_ output: String, frames: Int) -> [Range<Int>] {
        var regions: [Range<Int>] = []
        for line in output.components(separatedBy: "\n").flatMap({ $0.components(separatedBy: "\r") }).filter({ !$0.isEmpty }) {
            let fields = line.components(separatedBy: "\t")
            guard fields.count == 3,
                  let start = Double(fields[1]), let end = Double(fields[2]),
                  start.isFinite, end.isFinite, end > start, start >= 0
            else { continue }
            let range = Int(start * 10)..<min(frames, Int((end * 10).rounded(.up)))
            if !range.isEmpty { regions.append(range) }
        }
        return regions
    }

    /// Ranges of frames at or above `threshold`; a dip of at most `bridgeFrames` frames does not end an island.
    public static func islands(levels: [Float], threshold: Float, bridgeFrames: Int) -> [Range<Int>] {
        let bridge = max(0, bridgeFrames)
        var result: [Range<Int>] = []
        var start: Int?
        var lastBig: Int?
        var gap = 0
        for (i, level) in levels.enumerated() {
            guard level.isFinite else { continue }
            if level >= threshold {
                if let s = start {
                    if i - lastBig! - 1 <= bridge {
                        lastBig = i
                    } else {
                        result.append(s..<(lastBig! + 1))
                        start = i
                        lastBig = i
                    }
                } else {
                    start = i
                    lastBig = i
                }
                gap = 0
            } else if let s = start {
                gap += 1
                if gap > bridge {
                    result.append(s..<(lastBig! + 1))
                    start = nil
                    lastBig = nil
                    gap = 0
                }
            }
        }
        if let s = start, let lb = lastBig {
            result.append(s..<(lb + 1))
        }
        return result
    }

    /// The parts to transcribe: islands widened by `padFrames` on each side (kept within 0..<frameCount), joined while
    /// the gap is at most `joinGapFrames` and the joined part stays within `maxFrames`, and parts longer than
    /// `maxFrames` cut at their quietest frame between `minFrames` and `maxFrames` after the last cut.
    public static func segments(_ islands: [Range<Int>], levels: [Float], padFrames: Int, joinGapFrames: Int,
                                minFrames: Int, maxFrames: Int) -> [Range<Int>] {
        let pad = max(0, padFrames)
        let joinGap = max(0, joinGapFrames)
        let maxF = max(1, maxFrames)
        let minF = max(1, min(minFrames, maxF))
        let count = levels.count
        var parts: [Range<Int>] = []
        for island in islands {
            let s = max(0, island.lowerBound - pad)
            let e = min(count, island.upperBound + pad)
            guard s < e else { continue }
            if let last = parts.last, s - last.upperBound <= joinGap, e - last.lowerBound <= maxF {
                parts[parts.count - 1] = last.lowerBound..<max(last.upperBound, e)
            } else {
                parts.append(s..<e)
            }
        }
        var result: [Range<Int>] = []
        for part in parts {
            if part.count <= maxF {
                result.append(part)
                continue
            }
            var start = part.lowerBound
            while part.upperBound - start > maxF {
                let lo = start + minF
                let hi = min(part.upperBound - 1, start + maxF)
                var cut = lo
                var cutLevel: Float = .infinity
                for i in lo...hi {
                    let v = levels[i]
                    guard v.isFinite else { continue }
                    if v < cutLevel {
                        cutLevel = v
                        cut = i
                    }
                }
                // The quietest frame starts the next part (the objective: cut at that position).
                result.append(start..<cut)
                start = cut
            }
            result.append(start..<part.upperBound)
        }
        return result
    }
}
