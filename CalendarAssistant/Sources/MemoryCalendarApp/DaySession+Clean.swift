import Foundation
import CryptoKit
import CalendarDomain

/// The readable record (清書): for each transcribed piece, the local model reads Apple's transcript and, when
/// Whisper (large-v3, else kotoba-whisper) is on this Mac, a second one, and writes paragraphs a person can read later (2026-10-28).
/// The transcripts are never changed; a piece re-transcribed later gets a new record.
extension DaySession {
    /// Only records made from the transcripts the pieces have now (2026-11-01): on 10/27 ten pieces showed records from
    /// earlier transcripts (four re-transcribed as empty, six whose new record failed). The older records stay in the file.
    /// A piece with no current record reads as its transcript (2026-11-01): a piece corrected by hand vanished from
    /// this view until its record was made again. Empty when no piece has a current record yet.
    var cleanText: String {
        let digests = transcript.pieces.compactMapValues { $0.text.isEmpty ? nil : Self.digest($0.text) }
        let current = DayCleanBook.current(clean, digests: digests)
        guard !current.pieces.isEmpty else { return "" }
        return ReplacementDictionary.apply(DayCleanBook.readable(current, transcript: transcript, timeZone: .current),
                                           Self.replacements).text
    }

    /// The user's spellings, one "誤 → 正" per line in ローカルAIの設定 (2026-10-28). Applied when text is read or handed
    /// to the readable record; the transcript files are not changed.
    static var replacements: [Replacement] {
        (UserDefaults.standard.string(forKey: "replacementLines") ?? "").split(separator: "\n").compactMap { line in
            let parts = line.split(separator: /→|=>|->/, maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            return parts.count == 2 && !parts[0].isEmpty ? Replacement(from: parts[0], to: parts[1]) : nil
        }
    }

    /// Text for the readable record's model: invented phrases and runs left out (and noted), names respelled.
    func cleanInput(_ text: String, notes: inout [String]) -> String {
        let checked = HallucinationGuard.check(text)
        for finding in checked.findings {
            switch finding.reason {
            case .knownPhrase(let phrase): notes.append("\(finding.line + 1)行目: 定型の誤生成「\(phrase)」を外した")
            case .repetition(let unit): notes.append("\(finding.line + 1)行目: 「\(unit)」の繰り返しを縮めた")
            }
        }
        return ReplacementDictionary.apply(checked.kept, Self.replacements).text
    }

    /// The user's note on the day's scene (who, where), passed to the readable record (2026-10-28).
    var sceneNote: String {
        get { selected.map { UserDefaults.standard.string(forKey: Self.sceneKey($0)) ?? "" } ?? "" }
        set { if let selected { UserDefaults.standard.set(String(newValue.prefix(300)), forKey: Self.sceneKey(selected)) } }
    }

    private static func sceneKey(_ day: Date) -> String {
        "sceneNote-" + day.formatted(.iso8601.year().month().day())
    }

    /// Transcribed pieces still without a readable record (or with one made from older transcripts).
    var piecesWithoutClean: Int {
        guard let day else { return 0 }
        let sources = day.pieces.compactMap { piece -> (id: UUID, digest: String)? in
            guard let text = transcript.pieces[piece.chunkID.uuidString]?.text, !text.isEmpty else { return nil }
            return (piece.chunkID, Self.digest(text))
        }
        return (try? cleanBook.missing(sources, day: day.day).count) ?? sources.count
    }

    func makeClean(model: String) {
        guard let day else { return }
        run { [self] in
            let sources = day.pieces.compactMap { piece -> (piece: SessionChunkReceipt, text: String)? in
                guard let text = transcript.pieces[piece.chunkID.uuidString]?.text, !text.isEmpty else { return nil }
                return (piece, text)
            }
            let missing = Set(try cleanBook.missing(sources.map { ($0.piece.chunkID, Self.digest($0.text)) }, day: day.day))
            let todo = sources.filter { missing.contains($0.piece.chunkID) }
            guard !todo.isEmpty else { message = "この日の清書はすべてできています。"; return }
            // The second opinion is another recognizer than the one that wrote the transcript: Haas when parakeet wrote it
            // (2026-11-01), Apple's when Haas did, otherwise Whisper.
            let localFirst = LocalRecognizer.first != nil
            let second = localFirst || WhisperTranscriber.available
            var failed = 0
            let began = Date()
            for (index, item) in todo.enumerated() {
                try Task.checkCancellation()
                progress = (index, todo.count)
                let left = index == 0 ? "" : "・残り約\(Int(Date().timeIntervalSince(began) / Double(index) * Double(todo.count - index) / 60) + 1)分"
                message = "ローカルAIが清書しています(\(index + 1)/\(todo.count)\(left))。\(second ? "2つの書き起こしを突き合わせています。" : "")このMacの外には送りません。"
                do {
                    // The end of the previous piece's record tells kotoba-whisper what came before (PromptContext).
                    let previous = clean.pieces.values.filter { $0.start < item.piece.start }.max { $0.start < $1.start }
                    let prompt = previous.map { PromptContext.tail($0.paragraphs.map { "[\($0.time)] \($0.text)" }.joined(separator: "\n")) } ?? ""
                    let audio = receiver.audioURL(for: item.piece)
                    let kotobaRaw: String
                    if !second || receiver.isRetired(item.piece.chunkID) { kotobaRaw = "" }
                    else if localFirst { kotobaRaw = await WholePieceTranscriber().secondText(audio, start: item.piece.start) }
                    else { kotobaRaw = (try? await WhisperTranscriber().transcribe(audio, start: item.piece.start, prompt: prompt)) ?? "" }
                    var notes: [String] = []
                    let apple = cleanInput(item.text, notes: &notes)
                    let kotoba = cleanInput(kotobaRaw, notes: &notes)
                    if !notes.isEmpty, var record = coverage[item.piece.chunkID.uuidString] {
                        record.guardNotes = notes
                        coverage[item.piece.chunkID.uuidString] = record
                        try? saveCoverage(day.day)
                    }
                    // A long piece is written in parts of about 1200 characters (2026-11-01): whole, the six longest pieces
                    // of 10/27 came back cut off at the answer's limit (11:14: unreadable after 414 s).
                    var paragraphs: [CleanParagraph] = []
                    for batch in CleanBatches.split(primary: apple, second: kotoba, maxCharacters: 1200) {
                        paragraphs += try await LocalCleanService().paragraphs(apple: batch.primary, kotoba: batch.second, scene: sceneNote, model: model)
                    }
                    clean = try cleanBook.record(CleanPiece(start: item.piece.start, paragraphs: paragraphs,
                                                            model: model + (kotoba.isEmpty ? "" : " + " + (localFirst ? (LocalRecognizer.second?.rawValue ?? "apple-speech-transcriber") : WhisperTranscriber.name)),
                                                            sourceDigest: Self.digest(item.text)), id: item.piece.chunkID, day: day.day)
                } catch is CancellationError { throw CancellationError() }
                catch { failed += 1 }
            }
            message = failed == 0 ? "この日の清書ができました。数字が書き起こしに無い段落には「(要確認)」が付いています。"
                : "\(todo.count - failed)件を清書し、\(failed)件はできませんでした。もう一度押すと残りだけ行います。"
        }
    }

    static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
