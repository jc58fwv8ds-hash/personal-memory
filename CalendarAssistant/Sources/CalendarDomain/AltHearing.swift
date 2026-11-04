import Foundation

/// Another recognizer's hearing of a part, shown under the transcript's line (2026-11-01). Where voices overlap or one is
/// quiet, each recognizer writes a different person: on 2026-10-27 11:26:54 parakeet wrote one speaker and Haas the other.
/// A sentence only one other recognizer wrote is mostly wrong, so a stretch counts only when another one wrote it too.
public enum AltHearing {
    /// The letters compared: NFKC, without whitespace and the marks 、。,.!?！？「」『』・ー〜…
    public static func letters(_ text: String) -> [Character] {
        let removed: Set<Character> = ["、", "。", ",", ".", "!", "?", "！", "？", "「", "」", "『", "』", "・", "ー", "〜", "…"]
        return text
            .precomposedStringWithCompatibilityMapping
            .unicodeScalars
            .compactMap { scalar in
                let c = Character(scalar)
                return c.isWhitespace || removed.contains(c) ? nil : c
            }
    }

    /// The other recognizer's text to show under `base`'s line; nil when none is backed.
    public static func pick(base: String, others: [(model: String, text: String)], minRun: Int = 4) -> (model: String, text: String)? {
        let baseLetters = letters(base)
        let otherLetters = others.map { letters($0.text) }

        // LCS length between two letter arrays.
        func lcsLength(_ a: [Character], _ b: [Character]) -> Int {
            if a.isEmpty || b.isEmpty { return 0 }
            var prev = [Int](repeating: 0, count: b.count + 1)
            for i in 1...a.count {
                var curr = [Int](repeating: 0, count: b.count + 1)
                for j in 1...b.count {
                    if a[i - 1] == b[j - 1] {
                        curr[j] = prev[j - 1] + 1
                    } else {
                        curr[j] = max(prev[j], curr[j - 1])
                    }
                }
                prev = curr
            }
            return prev[b.count]
        }

        // The specified LCS walk: returns the indices in `text` that were skipped (not matched). The table holds the LCS
        // length of every pair of suffixes, so each step is a lookup (the generated walk recomputed two LCS per step).
        func skippedIndices(base: [Character], text: [Character]) -> [Int] {
            let n = base.count, m = text.count
            var table = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
            if n > 0 && m > 0 {
                for a in stride(from: n - 1, through: 0, by: -1) {
                    for b in stride(from: m - 1, through: 0, by: -1) {
                        table[a][b] = base[a] == text[b] ? table[a + 1][b + 1] + 1 : max(table[a + 1][b], table[a][b + 1])
                    }
                }
            }
            var i = 0
            var j = 0
            var skipped: [Int] = []
            while i < n && j < m {
                if base[i] == text[j] {
                    i += 1
                    j += 1
                } else if table[i + 1][j] == table[i][j] {
                    // If advancing base does not reduce the LCS length, advance base; else advance text.
                    i += 1
                } else {
                    skipped.append(j)
                    j += 1
                }
            }
            // What is left of `text` after `base` runs out is not in the LCS either.
            skipped += Array(j..<m)
            return skipped
        }

        // Extract runs of consecutive skipped indices of length >= minRun.
        func diffRuns(skipped: [Int], minRun: Int) -> [[Int]] {
            var runs: [[Int]] = []
            var current: [Int] = []
            for idx in skipped {
                if current.isEmpty || idx == current.last! + 1 {
                    current.append(idx)
                } else {
                    if current.count >= minRun { runs.append(current) }
                    current = [idx]
                }
            }
            if current.count >= minRun { runs.append(current) }
            return runs
        }

        var bestIndex: Int? = nil
        var bestScore = 0

        for k in 0..<others.count {
            let skipped = skippedIndices(base: baseLetters, text: otherLetters[k])
            let runs = diffRuns(skipped: skipped, minRun: minRun)
            var score = 0
            for run in runs {
                let runLength = run.count
                // Check if any other element (not self) has LCS >= 60% of runLength.
                var backed = false
                for m in 0..<others.count where m != k {
                    let lcs = lcsLength(Array(otherLetters[k][run[0]...run[run.count - 1]]), otherLetters[m])
                    if lcs * 10 >= runLength * 6 {
                        backed = true
                        break
                    }
                }
                if backed {
                    score += runLength
                }
            }
            if score >= 1 && score > bestScore {
                bestScore = score
                bestIndex = k
            }
        }

        guard let idx = bestIndex else { return nil }
        let trimmed = others[idx].text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (model: others[idx].model, text: trimmed)
    }
}
