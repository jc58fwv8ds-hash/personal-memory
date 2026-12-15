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
/// Haas stays only as the fallback when Cohere is not on this Mac. Whether Haas also serves as the readable
/// record's second opinion or as a hearer for AltHearing is undecided (2026-12-15), so neither is wired up:
/// the readable record's second opinion stays Apple's recognizer, as it was when Haas wrote the transcript,
/// and no alternative hearing is written. The speaker detector is unchanged; its model was re-fetched on
/// 2026-12-15 (`speech pull nemotron-3-diarization`, SHA-256 checked by speech.cpp) after it was found missing,
/// so speaker labels are written again. The VAD that cuts the parts is speech.cpp's Silero (SpeechParts).
/// Models are looked up in ~/Models/whisper and in speech.cpp's own cache; nothing is downloaded here.
enum LocalRecognizer: String {
    case cohere = "cohere-transcribe-2.0"
    case parakeet = "parakeet-tdt_ctc-0.6b-ja"
    case haas = "haas-ja-v1.0"
    case qwen3 = "qwen3-asr-1.7b"
    case reazon = "reazonspeech-v2"

    var file: String {
        switch self {
        case .cohere: "cohere-transcribe-2.1B-v2.0-Q8_0.gguf"
        case .parakeet: "parakeet-tdt_ctc-0.6B-ja-Q8_0.gguf"
        case .haas: "Haas-616M-ja-v1.0-Q8_0.gguf"
        case .qwen3: "Qwen3-ASR-1.7B-Q8_0.gguf"
        case .reazon: "reazonspeech-nemo-619M-v2-Q8_0.gguf"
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

    /// The recognizer that writes the transcript: the first one on this Mac.
    static var first: LocalRecognizer? { [.cohere, .parakeet, .haas].first { $0.available } }

    /// The other one, for the readable record. None while Cohere writes the transcript: Haas's role beyond
    /// fallback is undecided (2026-12-15), so the readable record's second opinion stays Apple's.
    static var second: LocalRecognizer? {
        guard first != .cohere else { return nil }
        return [.parakeet, .haas].first { $0.available && $0 != first }
    }

    /// The recognizers that also hear every part, for AltHearing: the others on this Mac. None while Cohere
    /// writes the transcript, for the same undecided reason as `second`. Note AltHearing.pick only writes a
    /// stretch another hearer backs, so a single hearer alone would never produce an alternative line.
    static var hearers: [LocalRecognizer] {
        guard first != .cohere else { return [] }
        return [.haas, .qwen3, .reazon].filter { $0.available && $0 != first }
    }

    static var engineNote: String {
        "\(LocalRecognizer.first?.rawValue ?? "") Q8_0 + speech.cpp \(tool == tool014 ? "0.14.0" : "0.10.0")"
            + (find(diarizerFile) != nil ? " + nemotron-3-diarization" : "")
            + (hearers.isEmpty ? "" : " + 別の聞き取り " + hearers.map(\.rawValue).joined(separator: ","))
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

    /// Every part's text with its time in the piece and, when the speaker detector is here, the voice heard most in it.
    func phrases(_ url: URL) async throws -> [TranscriptAssembler.Phrase] {
        try await heard(url, with: []).map(\.phrase)
    }

    /// The parts as `phrases`, each also heard by `others`: what each wrote (by `rawValue`), and as the phrase's
    /// alternative the one AltHearing picks.
    func heard(_ url: URL, with others: [LocalRecognizer]) async throws -> [(phrase: TranscriptAssembler.Phrase, others: [String: String])] {
        guard let tool = Self.tool, let model else { return [] }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let wav = folder.appendingPathComponent("piece.wav")
        _ = try await SpeechParts.run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16@16000", "-c", "1", url.path, wav.path])
        let file = try AVAudioFile(forReading: wav)
        let format = file.processingFormat
        guard file.length > 0, let all = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: all)) != nil, let samples = all.floatChannelData?[0] else { return [] }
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
        // Cohere hears parts of up to 30 s, the others the short parts above. On 2026-11-16's 300 s
        // (segment.wav, 2026-12-15) the short parts made Cohere write 「中国の立候補受付要領」 where the whole
        // file and the 30 s parts wrote 「中央区の立候補受付要領」; against the whole-file text the 30 s parts
        // agreed 0.971 and the short parts 0.956 (letters only). The trade-off is coarser phrases: a part can
        // hold two voices, so a speaker label, when the detector is here, names only the voice heard most.
        let parts = self == .cohere ? await SpeechParts.parts(of: url, levels: levels, minFrames: 150, maxFrames: 300)
                                     : await SpeechParts.shortParts(of: url, levels: levels)
        var files: [(start: Double, end: Double, url: URL)] = []
        for (number, part) in parts.enumerated() {
            let first = part.lowerBound * step, length = min(count, part.upperBound * step) - first
            guard length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length)),
                  let target = buffer.floatChannelData?[0] else { continue }
            buffer.frameLength = AVAudioFrameCount(length)
            memcpy(target, samples + first, length * MemoryLayout<Float>.size)
            let partURL = folder.appendingPathComponent(String(format: "p%04d.wav", number))
            let writer = try AVAudioFile(forWriting: partURL, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate,
                                                                          AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
                                                                          AVLinearPCMIsFloatKey: false])
            try writer.write(from: buffer)
            files.append((Double(first) / format.sampleRate, Double(first + length) / format.sampleRate, partURL))
        }
        guard !files.isEmpty else { return [] }
        try Task.checkCancellation()
        // One line per file, in the order given.
        let output = try await SpeechParts.run(tool, ["asr", model.path] + arguments + ["--format", "text"] + files.map(\.url.path), withLog: false)
        let lines = output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var heardBy: [(name: String, lines: [String])] = []
        for other in others {
            guard let otherModel = other.model else { continue }
            try Task.checkCancellation()
            // A recognizer that fails leaves the transcript as it is.
            guard let text = try? await SpeechParts.run(tool, ["asr", otherModel.path] + other.arguments + ["--format", "text"] + files.map(\.url.path), withLog: false) else { continue }
            heardBy.append((other.rawValue, text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)))
        }
        let turns = await Self.turns(wav)
        return zip(files, lines).enumerated().map { index, item in
            let texts = heardBy.map { (model: $0.name, text: index < $0.lines.count ? $0.lines[index] : "") }
            let alternative = texts.isEmpty ? nil : AltHearing.pick(base: item.1, others: texts)?.text
            let phrase = TranscriptAssembler.Phrase(start: item.0.start, end: item.0.end, text: item.1,
                                                    speaker: turns.isEmpty ? nil : SpeakerTurns.speaker(from: item.0.start, to: item.0.end, in: turns),
                                                    alternative: alternative)
            return (phrase, Dictionary(texts.map { ($0.model, $0.text) }, uniquingKeysWith: { a, _ in a }))
        }
    }

    /// Who speaks where in the piece; empty when the detector is not here or fails (the text is kept either way).
    static func turns(_ wav: URL) async -> [SpeakerTurns.Turn] {
        guard let tool, let model = find(diarizerFile),
              let output = try? await SpeechParts.run(tool, ["diarize", model.path, "--format", "text", wav.path], withLog: false) else { return [] }
        return SpeakerTurns.parse(output)
    }
}
