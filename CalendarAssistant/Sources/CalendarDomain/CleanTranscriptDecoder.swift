import Foundation

/// Checks the readable record the local model wrote for one piece (2026-10-28). The model answers with JSON only:
/// {"paragraphs":[{"time":"HH:mm","text":"…"}]}. A paragraph outside the piece's time is dropped; a paragraph with a
/// number the transcripts do not contain is kept but marked, because fixing mishearings can change numbers and the
/// record must not lose anything silently.
public enum CleanTranscriptDecoder {
    public struct InvalidAnswer: Error, Equatable { public init() {} }

    /// `sources`: the transcripts the model read (lines starting "[HH:mm] ").
    public static func decode(_ data: Data, sources: [String]) throws -> [CleanParagraph] {
        if data.count > 65536 { throw InvalidAnswer() }
        guard let top = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let paragraphs = top["paragraphs"] as? [Any] else { throw InvalidAnswer() }
        if paragraphs.count > 40 { throw InvalidAnswer() }

        var minutes: [Int] = []
        // Each source is several lines; "[HH:mm] " puts the colon at chars[3] and the bracket at chars[6].
        for line in sources.flatMap({ $0.split(separator: "\n") }) {
            guard line.hasPrefix("[") else { continue }
            let chars = Array(line)
            guard chars.count >= 8, chars[0] == "[", chars[3] == ":", chars[6] == "]", chars[7] == " ",
                  chars[1].isASCII, chars[2].isASCII, chars[4].isASCII, chars[5].isASCII,
                  let h = Int(String(chars[1...2])), let m = Int(String(chars[4...5])),
                  h >= 0, h <= 23, m >= 0, m <= 59 else { continue }
            minutes.append(h * 60 + m)
        }

        let sourceJoined = KanjiNumerals.normalize(sources.joined(separator: "\n").precomposedStringWithCompatibilityMapping)
        var result: [CleanParagraph] = []
        for element in paragraphs {
            guard let obj = element as? [String: Any],
                  let time = obj["time"] as? String, let text = obj["text"] as? String else { continue }
            let tchars = Array(time)
            guard tchars.count == 5, tchars[2] == ":",
                  let th = Int(String(tchars[0...1])), let tm = Int(String(tchars[3...4])),
                  th >= 0, th <= 23, tm >= 0, tm <= 59 else { continue }
            if !minutes.isEmpty {
                let tmin = th * 60 + tm
                if tmin < minutes.min()! || tmin > minutes.max()! { continue }
            }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= 2000 else { continue }

            var needsCheck = trimmed.contains("[?]")
            if !needsCheck {
                let decomposed = KanjiNumerals.normalize(trimmed.precomposedStringWithCompatibilityMapping)
                var index = decomposed.startIndex
                while index < decomposed.endIndex {
                    let ch = decomposed[index]
                    // Digits only (full-width digits are ASCII after the mapping); kanji numerals are not numbers here.
                    if ch.isASCII && ch.isNumber {
                        var end = index
                        while end < decomposed.endIndex, decomposed[end].isASCII && decomposed[end].isNumber { end = decomposed.index(after: end) }
                        let run = String(decomposed[index..<end])
                        if !sourceJoined.contains(run) { needsCheck = true; break }
                        index = end
                    } else {
                        index = decomposed.index(after: index)
                    }
                }
            }
            result.append(CleanParagraph(time: time, text: trimmed, needsCheck: needsCheck))
        }
        return result
    }
}
