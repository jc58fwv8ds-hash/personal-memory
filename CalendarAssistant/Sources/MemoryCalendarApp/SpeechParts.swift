import Foundation
import CalendarDomain

/// The parts of a piece to transcribe, from where people speak (2026-10-28). Speech islands come from Silero VAD when
/// whisper.cpp's whisper-vad-speech-segments and the model are on this Mac (a synthetic conversation with a television
/// underneath: 10.7% CER), otherwise from the level (13.8%); the old quietest-moment cuts gave 24.0%. Islands are
/// padded 0.6 s and joined into parts of at most `maxFrames` (SpeechIslands), so no long silence stays inside a part.
enum SpeechParts {
    static let sileroModel = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Models/whisper/ggml-silero-v5.1.2.bin")
    static let sileroTool = ["/opt/homebrew/bin/whisper-vad-speech-segments", "/usr/local/bin/whisper-vad-speech-segments"]
        .first { FileManager.default.isExecutableFile(atPath: $0) }

    /// `levels`: one value per 100 ms of the piece. Ranges are in those frames.
    static func parts(of url: URL, levels: [Float], minFrames: Int, maxFrames: Int) async -> [Range<Int>] {
        let islands = await silero(url, frames: levels.count) ?? levelIslands(levels)
        return SpeechIslands.segments(islands, levels: levels, padFrames: 6, joinGapFrames: 10, minFrames: minFrames, maxFrames: maxFrames)
    }

    /// Speech regions padded 0.3 s and joined while the gap is at most 1 s and the part stays within 6 s, for the
    /// speech.cpp recognizers (2026-11-01): on 2026-10-27's 10 minutes Haas wrote 1715 characters from parts up to 25 s,
    /// 1895 up to 6 s and 2099 unjoined, with the synthetic conversation unchanged at 3.1% CER; parakeet made 5.1% at
    /// 6 s against 4.6% unjoined. A single region longer than 25 s is still cut at its quietest moment.
    static func shortParts(of url: URL, levels: [Float]) async -> [Range<Int>] {
        let islands = await silero(url, frames: levels.count) ?? levelIslands(levels)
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
    static func sileroSpeechSeconds(_ url: URL) async -> Int? {
        guard let islands = await silero(url, frames: Int.max) else { return nil }
        return islands.reduce(0) { $0 + $1.count } / 10
    }

    /// Frames at least 10 dB above the piece's quiet floor (its 10th percentile), with dips up to 0.5 s bridged.
    static func levelIslands(_ levels: [Float]) -> [Range<Int>] {
        guard !levels.isEmpty else { return [] }
        let floor = levels.sorted()[levels.count / 10]
        return SpeechIslands.islands(levels: levels, threshold: floor + 10, bridgeFrames: 5)
    }

    /// Silero's speech segments (reported in 10 ms units) as 100 ms frames; nil when it cannot run here.
    private static func silero(_ url: URL, frames: Int) async -> [Range<Int>]? {
        guard let tool = sileroTool, FileManager.default.fileExists(atPath: sileroModel.path) else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let wav = folder.appendingPathComponent("piece.wav")
            _ = try await run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16@16000", "-c", "1", url.path, wav.path])
            let output = try await run(tool, ["-vm", sileroModel.path, "-f", wav.path])
            let islands = output.matches(of: #/start = ([\d.]+), end = ([\d.]+)/#).compactMap { match -> Range<Int>? in
                guard let start = Double(match.1), let end = Double(match.2) else { return nil }
                let range = Int(start / 10)..<min(frames, Int((end / 10).rounded(.up)))
                return range.isEmpty ? nil : range
            }
            return islands
        } catch {
            return nil
        }
    }

    /// Reads the output while the tool runs: whisper.cpp logs a lot, and waiting for the exit first would stall once
    /// the pipe is full.
    static func run(_ path: String, _ arguments: [String], withLog: Bool = true) async throws -> String {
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
            guard process.terminationStatus == 0 else {
                throw CalendarFlowError.message("\(URL(fileURLWithPath: path).lastPathComponent) が失敗しました。")
            }
            return String(decoding: data, as: UTF8.self)
        }.value
    }
}
