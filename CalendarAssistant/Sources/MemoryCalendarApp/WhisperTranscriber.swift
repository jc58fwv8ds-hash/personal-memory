import Foundation
import CalendarDomain

/// The second transcript, written with Whisper for the readable record (2026-10-28). Apple's recognizer is the quick
/// first pass; this is the later, more careful one (the two-stage practice in research passed on by the user).
///
/// On 2026-10-27 pieces with much talk, Whisper large-v3 heard words the others missed ("実際増えている", "アルハチ",
/// "間違いなくそれは足りるよ") in about 30 s per 10-minute piece; kotoba-whisper v2.0 fed a whole piece repeated and
/// reordered sentences. So large-v3 is used when it is on this Mac, kotoba-whisper otherwise. whisper.cpp's own Silero
/// VAD cuts the piece, no previous text is carried over (-mc 0), and the prompt is only the end of the previous
/// piece's readable record (PromptContext), never a list of names.
struct WhisperTranscriber: Sendable {
    static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Models/whisper")
    static let models = ["ggml-large-v3.bin", "ggml-kotoba-whisper-v2.0.bin"]
    static let tool = ["/opt/homebrew/bin/whisper-cli", "/usr/local/bin/whisper-cli"].first { FileManager.default.isExecutableFile(atPath: $0) }

    static var model: URL? {
        models.map { folder.appendingPathComponent($0) }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static var available: Bool { tool != nil && model != nil }

    /// "large-v3" or "kotoba-whisper-v2.0", for the record of what wrote a readable record.
    static var name: String { model?.lastPathComponent.replacingOccurrences(of: "ggml-", with: "").replacingOccurrences(of: ".bin", with: "") ?? "" }

    /// "[HH:mm] text" lines for the piece that started at `start`.
    func transcribe(_ url: URL, start: Date, prompt: String = "") async throws -> String {
        guard let tool = Self.tool, let model = Self.model else { return "" }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let wav = folder.appendingPathComponent("piece.wav")
        _ = try await SpeechParts.run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16@16000", "-c", "1", url.path, wav.path])
        var arguments = ["-m", model.path, "-l", "ja", "-np", "-mc", "0", "-f", wav.path]
        if FileManager.default.fileExists(atPath: SpeechParts.sileroModel.path) {
            arguments += ["--vad", "-vm", SpeechParts.sileroModel.path]
        }
        if !prompt.isEmpty { arguments += ["--prompt", prompt] }
        let output = try await SpeechParts.run(tool, arguments, withLog: false)
        // Lines look like "[00:01:02.340 --> 00:01:05.120]  text".
        let phrases = output.split(separator: "\n").compactMap { line -> TranscriptAssembler.Phrase? in
            guard let m = line.firstMatch(of: #/^\[(\d+):(\d+):([\d.]+) --> (\d+):(\d+):([\d.]+)\]\s*(.*)$/#),
                  let h1 = Double(m.1), let m1 = Double(m.2), let s1 = Double(m.3),
                  let h2 = Double(m.4), let m2 = Double(m.5), let s2 = Double(m.6) else { return nil }
            return TranscriptAssembler.Phrase(start: h1 * 3600 + m1 * 60 + s1, end: h2 * 3600 + m2 * 60 + s2, text: String(m.7))
        }
        return TranscriptAssembler.lines(phrases, pieceStart: start, timeZone: .current)
    }
}
