import Foundation

/// The user's own spellings for names the recognizer gets wrong, applied after transcription (2026-10-28). Research
/// passed on by the user: giving names to the recognizer as a prompt fixed mistakes in place, so names belong in a
/// deterministic replacement instead. The transcript on disk is never changed; this is applied when it is read.
public struct Replacement: Codable, Equatable, Sendable {
    public var from: String
    public var to: String
    public init(from: String, to: String) { self.from = from; self.to = to }
}

public enum ReplacementDictionary {
    public static func apply(_ text: String, _ entries: [Replacement]) -> (text: String, count: Int) {
        let valid = entries.filter { !$0.from.isEmpty && $0.from != $0.to }
        var count = 0
        let lines = text.components(separatedBy: "\n")
        let processed = lines.map { line -> String in
            var prefix = ""
            var rest = line
            if line.hasPrefix("[") {
                let chars = Array(line)
                // A line that is only the mark ("[10:01] ", eight characters) keeps it too.
                if chars.count >= 8,
                   chars[1].isNumber, chars[2].isNumber, chars[3] == ":",
                   chars[4].isNumber, chars[5].isNumber, chars[6] == "]", chars[7] == " " {
                    prefix = String(chars[0..<8])
                    rest = String(chars[8...])
                }
            }
            let restChars = Array(rest)
            var result: [Character] = []
            var i = 0
            while i < restChars.count {
                var best: Replacement?
                var bestLen = 0
                for entry in valid {
                    let fromChars = Array(entry.from)
                    if fromChars.count > bestLen,
                       restChars.count - i >= fromChars.count,
                       Array(restChars[i..<(i + fromChars.count)]) == fromChars {
                        best = entry
                        bestLen = fromChars.count
                    }
                }
                if let best {
                    result.append(contentsOf: Array(best.to))
                    i += bestLen
                    count += 1
                } else {
                    result.append(restChars[i])
                    i += 1
                }
            }
            return prefix + String(result)
        }
        return (processed.joined(separator: "\n"), count)
    }
}
