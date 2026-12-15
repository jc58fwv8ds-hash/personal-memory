import Foundation
import AVFoundation
import CalendarDomain

/// Japanese recognizers and the speaker detector run through speech.cpp (MIT) on this Mac's GPU (2026-11-01).
///
/// After trying Haas-ja-v1.0 on 2026-10-27 the user still found sentences that made no sense and different people's
/// words on one line. Measured on the same 10 minutes of 2026-10-27 cut into Silero speech regions joined up to 6 s:
/// parakeet-tdt_ctc-0.6b-ja wrote 2230 characters and read most naturally ("なんでそんな増えたの?", "在庫なんぼで500"),
/// Haas 1895 with more misheard words ("500歩", "大仏"); reazonspeech-v2 dropped words and qwen3-asr-1.7b wrote Chinese.
/// On the synthetic conversation Haas made 3.1% CER and parakeet 5.1%. Joining regions up to 25 s, as before, lost
/// words in long parts (Haas 1715 characters). So parakeet writes the transcript and Haas is the second opinion for
/// the readable record. Nemotron diarization (99M) names the voice heard most in each part; it told two people and a
/// television apart in the synthetic conversation.
/// 2026-11-01: where voices overlap each recognizer writes a different person (11:26:54: parakeet one speaker, Haas the
/// other). Haas, Qwen3-ASR and ReazonSpeech now hear every part too; a stretch parakeet missed is written under its line
/// when another of them wrote it as well (AltHearing). The user listened to three such places: two were really said, one
/// (「いやいやいや」, written by Qwen3 and Reazon alike) was not. Without Qwen3 none of the real ones was backed. Qwen3
/// takes about 98 s for a 10-minute piece, the others a few seconds.
/// 2026-12-15: the main recognizer is Cohere Transcribe 2 (2B) through speech.cpp 0.14.0
/// (cohere-transcribe-2.1B-v2.0-Q8_0.gguf, --language ja, --transcript-mode verbatim), decided from the A/B
/// measurement on 2026-11-16's real audio (~/pm-asr-ab/COMPARISON.md: 300 s in 6.16 s warm, about 2.43 GiB).
/// 2026-12-15 (Factory instruction, same day): one entrance only — VAD parts, diarization, Cohere as the main
/// line. No alternative recognizer is the default: when Cohere is not on this Mac transcription stops with a
/// recorded failure instead of silently falling back. Haas is kept only to cross-check proper nouns for the
/// readable record (the second opinion), never to replace the main line; parakeet/Qwen3/Reazon and the
/// AltHearing hearers are no longer wired up. The speaker detector is unchanged; its model was re-fetched on
/// 2026-12-15 (`speech pull nemotron-3-diarization`, SHA-256 checked by speech.cpp) after it was found missing,
/// so speaker labels are written again. The VAD that cuts the parts is speech.cpp's Silero (SpeechParts).
/// Models are looked up in ~/Models/whisper and in speech.cpp's own cache; nothing is downloaded here.
enum LocalRecognizer: String {
    case cohere = "cohere-transcribe-2.0"
    case haas = "haas-ja-v1.0"

    var file: String {
        switch self {
        case .cohere: "cohere-transcribe-2.1B-v2.0-Q8_0.gguf"
        case .haas: "Haas-616M-ja-v1.0-Q8_0.gguf"
        }
    }

    static let diarizerFile = "Nemotron-3-Diarization-99M-Q8_0.gguf"
    /// speech.cpp 0.14.0 is the release that runs Cohere Transcribe 2; 0.10.0 refuses --transcript-mode.
    static let tool014 = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Tools/speech.cpp-0.14.0/speech").path
    static let tool = [tool014,
                       FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Tools/speech.cpp-0.10.0/speech").path,
                       "/opt/homebrew/bin/speech", "/usr/local/bin/speech"].first { FileManager.default.isExecutableFile(atPath: $0) }

    var model: URL? { Self.find(file) }
    /// Cohere only counts as here when the 0.14.0 tool is here too; the older tool cannot run it.
    var available: Bool { model != nil && (self == .cohere ? FileManager.default.isExecutableFile(atPath: Self.tool014) : Self.tool != nil) }

    /// Extra `speech asr` options this recognizer takes; the others refuse Cohere's.
    var arguments: [String] { self == .cohere ? ["--language", "ja", "--transcript-mode", "verbatim"] : [] }

    /// The recognizer that writes the transcript: Cohere, and only Cohere (one entrance, 2026-12-15).
    static var first: LocalRecognizer? { LocalRecognizer.cohere.available ? .cohere : nil }

    /// The cross-check for the readable record: Haas, for proper nouns only. It never writes the transcript.
    static var second: LocalRecognizer? { LocalRecognizer.haas.available ? .haas : nil }

    static var engineNote: String {
        "\(LocalRecognizer.first?.rawValue ?? "") Q8_0 + speech.cpp \(tool == tool014 ? "0.14.0" : "0.10.0")"
            + (find(diarizerFile) != nil ? " + nemotron-3-diarization" : " + 話者分離なし(モデル不在)")
    }

    static func find(_ name: String) -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let direct = home.appendingPathComponent("Models/whisper/\(name)")
        if FileManager.default.fileExists(atPath: direct.path) { return direct }
        // speech.cpp keeps fetched models in <cache>/<repository>/<sha256>/<file>.
        let cache = home.appendingPathComponent("Library/Caches/speech.cpp/models")
        let repositories = (try? FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil)) ?? []
        for repository in repositories {
            for revision in (try? FileManager.default.contentsOfDirectory(at: repository, includingPropertiesForKeys: nil)) ?? [] {
                let candidate = revision.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            }
        }
        return nil
    }

    /// What one piece's hearing produced: phrases, and notes on anything that went wrong or had to be repaired
    /// (loop re-splits, a failed diarizer), so a broken route is recorded instead of silently dropped (2026-12-15).
    struct Heard {
        var phrases: [TranscriptAssembler.Phrase]
        var notes: [String]
    }

    func phrases(_ url: URL) async throws -> [TranscriptAssembler.Phrase] {
        try await heard(url).phrases
    }

    /// VAD parts -> ASR -> speaker labels, with loop repair: a part whose text loops (LoopGuard), or a batch
    /// that ended in failure (rc=3, one part cut off at the maximum output), is split at its quietest middle
    /// frame and re-heard, recursively to 3 s; a part still looping there is collapsed. Measured on the 18
    /// flagged chunks of the all-days rewrite: repetition 0.135-0.659 fell to 0 in 17, 0.062 in one.
    func heard(_ url: URL) async throws -> Heard {
        guard let tool = Self.tool, let model else {
            throw CalendarFlowError.message("\(rawValue) のモデルか speech.cpp がこのMacにありません。代替の認識には落とさず止めています。")
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let wav = folder.appendingPathComponent("piece.wav")
        _ = try await SpeechParts.run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16@16000", "-c", "1", url.path, wav.path])
        let file = try AVAudioFile(forReading: wav)
        let format = file.processingFormat
        guard file.length > 0, let all = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: all)) != nil, let samples = all.floatChannelData?[0] else {
            throw CalendarFlowError.message("音声を読み込めませんでした。")
        }
        let count = Int(all.frameLength), step = max(1, Int(format.sampleRate / 10))
        var levels: [Float] = []
        var index = 0
        while index < count {
            let n = min(step, count - index)
            var sum: Float = 0
            for k in 0..<n { sum += samples[index + k] * samples[index + k] }
            levels.append(10 * log10(max(sum / Float(n), 1e-12)))
            index += step
        }
        // Cohere hears parts of up to 30 s, Haas (proper-noun cross-check) the short parts. On 2026-11-16's
        // 300 s the short parts made Cohere write a wrong place name where the 30 s parts wrote it right.
        let parts = self == .cohere ? try await SpeechParts.parts(of: url, levels: levels, minFrames: 150, maxFrames: 300)
                                     : try await SpeechParts.shortParts(of: url, levels: levels)
        guard !parts.isEmpty else { return Heard(phrases: [], notes: []) }
        let context = Context(tool: tool, model: model.path, arguments: arguments, folder: folder,
                              format: format, samples: samples, count: count, step: step, levels: levels)
        try Task.checkCancellation()
        let batch = try await context.asr(parts)
        var notes: [String] = []
        if batch.status != 0 {
            notes.append("ASRが rc=\(batch.status) で終わったため、繰り返しのある区間を割って聞き直しました")
        }
        var resolved: [(part: Range<Int>, text: String)] = []
        for (number, part) in parts.enumerated() {
            let text = number < batch.lines.count ? batch.lines[number] : ""
            resolved += try await context.resolve(part, text: text, failed: batch.status != 0, depth: 0, notes: &notes)
        }
        let diarized = await Self.turns(wav)
        if let note = diarized.note { notes.append(note) }
        let phrases = resolved.map { item in
            let start = Double(item.part.lowerBound * step) / format.sampleRate
            let end = Double(min(count, item.part.upperBound * step)) / format.sampleRate
            return TranscriptAssembler.Phrase(start: start, end: end, text: item.text,
                speaker: diarized.turns.isEmpty ? nil : SpeakerTurns.speaker(from: start, to: end, in: diarized.turns))
        }
        return Heard(phrases: phrases, notes: notes)
    }

    /// One hearing's working state: the piece's samples and how to write and hear a part of it.
    private struct Context {
        let tool: String
        let model: String
        let arguments: [String]
        let folder: URL
        let format: AVAudioFormat
        let samples: UnsafeMutablePointer<Float>
        let count: Int
        let step: Int
        let levels: [Float]

        func asr(_ parts: [Range<Int>]) async throws -> (lines: [String], status: Int32) {
            var files: [URL] = []
            for part in parts {
                let first = part.lowerBound * step, length = min(count, part.upperBound * step) - first
                guard length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length)),
                      let target = buffer.floatChannelData?[0] else { continue }
                buffer.frameLength = AVAudioFrameCount(length)
                memcpy(target, samples + first, length * MemoryLayout<Float>.size)
                let partURL = folder.appendingPathComponent(UUID().uuidString + ".wav")
                let writer = try AVAudioFile(forWriting: partURL, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate,
                                                                              AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                                                                              AVLinearPCMIsFloatKey: false])
                try writer.write(from: buffer)
                files.append(partURL)
            }
            // One line per file, in the order given. A non-zero exit (rc=3: a part hit the output limit while
            // looping) still returns the lines; the caller repairs instead of failing the whole piece.
            let result = try await SpeechParts.runAllowingFailure(tool, ["asr", model] + arguments + ["--format", "text"] + files.map(\.path))
            var lines = result.output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            while lines.count < files.count { lines.append("") }
            return (lines, result.status)
        }

        /// The part's text, repaired: split and re-hear while it loops and is longer than 3 s (depth at most 4);
        /// collapse a run that still loops at the bottom. A failed batch with no visible loop is re-heard alone
        /// once, so the failing part is found instead of guessed.
        func resolve(_ part: Range<Int>, text: String, failed: Bool, depth: Int, notes: inout [String]) async throws -> [(part: Range<Int>, text: String)] {
            let seconds = Double(part.count) / 10
            let looping = LoopGuard.isLoop(text, durationSeconds: seconds)
            guard looping || (failed && depth == 0) else { return [(part, text)] }
            if !looping {
                let alone = try await asr([part])
                if alone.status == 0, !LoopGuard.isLoop(alone.lines[0], durationSeconds: seconds) {
                    return [(part, alone.lines[0])]
                }
                return try await resolve(part, text: alone.lines[0], failed: false, depth: depth, notes: &notes)
            }
            guard seconds > 3, depth < 4, let cut = LoopGuard.splitFrame(part, levels: levels) else {
                notes.append("\(Int(seconds))秒の区間の繰り返しを縮めました")
                return [(part, LoopGuard.collapsed(text))]
            }
            notes.append("\(Int(seconds))秒の区間で繰り返し生成を検出し、割って聞き直しました")
            var result: [(part: Range<Int>, text: String)] = []
            for half in [part.lowerBound..<cut, cut..<part.upperBound] {
                try Task.checkCancellation()
                let heard = try await asr([half])
                result += try await resolve(half, text: heard.lines[0], failed: heard.status != 0, depth: depth + 1, notes: &notes)
            }
            return result
        }
    }

    /// Who speaks where in the piece. A missing or failing detector is a recorded note, not a silent empty
    /// result: the text is kept, and the record says the labels are missing and why (2026-12-15).
    static func turns(_ wav: URL) async -> (turns: [SpeakerTurns.Turn], note: String?) {
        guard let tool else { return ([], "話者分離ができません: speech.cpp がありません") }
        guard let model = find(diarizerFile) else { return ([], "話者分離ができません: nemotron-3-diarization のモデルがありません") }
        do {
            let output = try await SpeechParts.run(tool, ["diarize", model.path, "--format", "text", wav.path], withLog: false)
            return (SpeakerTurns.parse(output), nil)
        } catch {
            return ([], "話者分離に失敗しました: \(error.localizedDescription)")
        }
    }
}
