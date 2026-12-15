import Foundation
import CalendarDomain

/// The parts of a piece to transcribe, from where people speak (2026-10-28). Speech islands come from Silero VAD when
/// it is on this Mac (a synthetic conversation with a television underneath: 10.7% CER), otherwise from the level
/// (13.8%); the old quietest-moment cuts gave 24.0%. Islands are padded 0.6 s and joined into parts of at most
/// `maxFrames` (SpeechIslands), so no long silence stays inside a part. That split is what keeps Cohere from filling
/// long silences with repeated text: on the sparse days 2026-10-30 and 2026-11-10 a whole 10-minute piece wrote
/// 2.30x and 1.57x the existing characters with 16% and 15% of them in repeated 12-character shingles, while the
/// VAD parts wrote 0.91x and 0.89x with none repeated (2026-12-15, ~/pm-cohere-vad-trial).
/// 2026-12-15: the detector is speech.cpp's `vad` (silero-vad-309K-v6.2, `speech pull silero-vad`). The Homebrew
/// whisper-vad-speech-segments binary stopped loading when its ggml dylib moved, which silently left the level
/// islands in charge. Since the Factory instruction of the same day VAD is mandatory and there is no level
/// fallback: a missing or failing detector stops transcription with a recorded failure instead of quietly
/// cutting by level.
enum SpeechParts {
    static let sileroModel = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Models/whisper/ggml-silero-v5.1.2.bin")
    static let sileroTool = ["/opt/homebrew/bin/whisper-vad-speech-segments", "/usr/local/bin/whisper-vad-speech-segments"]
        .first { FileManager.default.isExecutableFile(atPath: $0) }
    static let speechVadModelFile = "silero-vad-309K-v6.2-F32.gguf"

    /// Which detector will run, for the record's engine note.
    static var vadNote: String {
        if LocalRecognizer.tool != nil, LocalRecognizer.find(speechVadModelFile) != nil { return "silero-vad-v6.2" }
        if sileroTool != nil, FileManager.default.fileExists(atPath: sileroModel.path) { return "silero-v5.1.2" }
        return "VADなし(故障として記録)"
    }

    /// `levels`: one value per 100 ms of the piece. Ranges are in those frames.
    static func parts(of url: URL, levels: [Float], minFrames: Int, maxFrames: Int) async throws -> [Range<Int>] {
        let islands = try await silero(url, frames: levels.count)
        return SpeechIslands.segments(islands, levels: levels, padFrames: 6, joinGapFrames: 10, minFrames: minFrames, maxFrames: maxFrames)
    }

    /// Speech regions padded 0.3 s and joined while the gap is at most 1 s and the part stays within 6 s, for the
    /// speech.cpp recognizers (2026-11-01): on 2026-10-27's 10 minutes Haas wrote 1715 characters from parts up to 25 s,
    /// 1895 up to 6 s and 2099 unjoined, with the synthetic conversation unchanged at 3.1% CER; parakeet made 5.1% at
    /// 6 s against 4.6% unjoined. A single region longer than 25 s is still cut at its quietest moment.
    static func shortParts(of url: URL, levels: [Float]) async throws -> [Range<Int>] {
        let islands = try await silero(url, frames: levels.count)
        var joined: [Range<Int>] = []
        for island in islands {
            let start = max(joined.last?.upperBound ?? 0, island.lowerBound - 3), end = min(levels.count, island.upperBound + 3)
            guard start < end else { continue }
            if let last = joined.last, start - last.upperBound <= 10, end - last.lowerBound <= 60 {
                joined[joined.count - 1] = last.lowerBound..<end
            } else {
                joined.append(start..<end)
            }
        }
        return joined.flatMap { SpeechIslands.segments([$0], levels: levels, padFrames: 0, joinGapFrames: 0, minFrames: 100, maxFrames: 250) }
    }

    /// Seconds of speech Silero hears in the piece, nil when it cannot run here. The level counted footsteps and
    /// rustling too: on 2026-10-27 three "words may be missing" pieces had 292, 175 and 249 s by level but 13, 0 and
    /// 2 s by Silero, and every recognizer wrote almost nothing for them (2026-10-28).
    static func sileroSpeechSeconds(_ url: URL) async throws -> Int {
        try await silero(url, frames: Int.max).reduce(0) { $0 + $1.count } / 10
    }

    /// Silero's speech regions as 100 ms frames. An empty result is a real answer (no speech); a missing or
    /// failing detector throws, so the failure is recorded instead of silently cutting by level (2026-12-15).
    private static func silero(_ url: URL, frames: Int) async throws -> [Range<Int>] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wav = folder.appendingPathComponent("piece.wav")
        _ = try await run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16@16000", "-c", "1", url.path, wav.path])
        if let tool = LocalRecognizer.tool, let model = LocalRecognizer.find(speechVadModelFile) {
            let output = try await run(tool, ["vad", model.path, "--format", "text", wav.path], withLog: false)
            return SpeechIslands.vadRegions(output, frames: frames)
        }
        guard let tool = sileroTool, FileManager.default.fileExists(atPath: sileroModel.path) else {
            throw CalendarFlowError.message("音声区間の検出(VAD)ができません: silero-vad のモデルがありません。音量分割には落とさず止めています。")
        }
        let output = try await run(tool, ["-vm", sileroModel.path, "-f", wav.path])
        return output.matches(of: #/start = ([\d.]+), end = ([\d.]+)/#).compactMap { match -> Range<Int>? in
            guard let start = Double(match.1), let end = Double(match.2) else { return nil }
            let range = Int(start / 10)..<min(frames, Int((end / 10).rounded(.up)))
            return range.isEmpty ? nil : range
        }
    }

    /// Reads the output while the tool runs: whisper.cpp logs a lot, and waiting for the exit first would stall once
    /// the pipe is full.
    static func run(_ path: String, _ arguments: [String], withLog: Bool = true) async throws -> String {
        let result = try await runAllowingFailure(path, arguments, withLog: withLog)
        guard result.status == 0 else {
            throw CalendarFlowError.message("\(URL(fileURLWithPath: path).lastPathComponent) が失敗しました(rc=\(result.status))。")
        }
        return result.output
    }

    /// As `run`, but a non-zero exit returns its output and status: ASR rc=3 still carries the lines, and the
    /// looping part among them is repaired instead of failing the whole piece (LoopGuard, 2026-12-15).
    static func runAllowingFailure(_ path: String, _ arguments: [String], withLog: Bool = false) async throws -> (output: String, status: Int32) {
        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
            let output = Pipe()
            process.standardOutput = output
            process.standardError = withLog ? output : FileHandle.nullDevice
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (String(decoding: data, as: UTF8.self), process.terminationStatus)
        }.value
    }
}
