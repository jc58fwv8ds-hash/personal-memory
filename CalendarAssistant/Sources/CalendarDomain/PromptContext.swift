import Foundation

/// What the recognizer is told about the moment before a part (2026-10-28): the end of the previous piece's readable
/// record, at most about 150-200 characters and starting at a sentence, as research passed on by the user found works
/// (names as a prompt fixed mistakes in place; they go to the replacement dictionary instead).
public enum PromptContext {
    public static func tail(_ cleanText: String, limit: Int = 200) -> String {
        let effectiveLimit = max(1, limit)
        let lines = cleanText
            .components(separatedBy: "\n")
            .filter { !$0.isEmpty }
            .map { line -> String in
                var s = line
                if s.hasPrefix("[") {
                    let chars = Array(s)
                    // "[HH:mm] " is eight characters: the bracket is chars[6], the space chars[7].
                    if chars.count >= 8,
                       chars[1].isNumber, chars[2].isNumber, chars[3] == ":",
                       chars[4].isNumber, chars[5].isNumber, chars[6] == "]", chars[7] == " " {
                        s.removeFirst(8)
                    }
                }
                if s.hasSuffix(" (要確認)") {
                    s.removeLast(" (要確認)".count)
                }
                return s.trimmingCharacters(in: .whitespaces)
            }
            .filter { !$0.isEmpty }
        let joined = lines.joined(separator: "")
        if joined.count <= effectiveLimit {
            return joined
        }
        let tail = String(joined.suffix(effectiveLimit))
        let sentenceEnders: Set<Character> = ["。", "！", "？", "!", "?"]
        if let idx = tail.firstIndex(where: { sentenceEnders.contains($0) }) {
            let after = tail.index(after: idx)
            if after != tail.endIndex {
                return String(tail[after...])
            }
        }
        return tail
    }
}
