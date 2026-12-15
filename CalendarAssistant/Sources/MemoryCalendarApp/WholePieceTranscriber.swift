import Foundation
@preconcurrency import Speech
import AVFoundation
import CalendarDomain

/// One 10-minute piece transcribed as a whole, on this Mac (2026-10-27).
///
/// The older path cut each piece into 50-second sections for SFSpeechRecognizer, which finalized at the first pause and
/// dropped the rest: on 2026-10-27 it returned 0–8 characters for pieces where SpeechTranscriber (macOS 26) returned
/// 85–541. Personal Memory must keep every word, so the whole piece goes to SpeechTranscriber, every phrase is kept with
/// its time (TranscriptAssembler), and the result says how much speech it had to cover (TranscriptCoverage).
struct PieceTranscription: Codable, Equatable, Sendable {
    var text: String
    var speechSeconds: Int
    var characters: Int
    /// "speech-transcriber" (cut at pauses, macOS 26+) or "legacy-50s" (older macOS).
    var method: String
    var suspect: Bool
    /// What HallucinationGuard left out of the readable record's input (2026-10-28); the transcript keeps everything.
    var guardNotes: [String]? = nil

    /// 2026-10-29 (integrated instructions P0-5/6): silence and failure are not the same, and a result keeps its
    /// phrases with times and what produced it. Older records decode with these nil.
    enum Status: String, Codable, Sendable {
        /// The voice detector heard no speech and nothing was written.
        case noSpeech
        /// Text roughly in line with the speech heard.
        case success
        /// Speech was heard but little or nothing was written: listen and check.
        case needsReview
    }
    var status: Status? = nil
    var phrases: [Phrase]? = nil
    /// Recognizer, voice detector and OS that produced it, for comparing runs later.
    var engine: String? = nil
    var transcribedAt: Date? = nil
    /// 2026-11-23 (MicChoice): stretches of 30 s taken from the iPhone, out of the stretches where either device heard
    /// something; and the Watch's own phrases, kept when any stretch came from the iPhone.
    var phoneStretches: Int? = nil
    var heardStretches: Int? = nil
    var watchPhrases: [Phrase]? = nil

    struct Phrase: Codable, Equatable, Sendable {
        var start: Double; var end: Double; var text: String; var speaker: Int? = nil
        /// What the other recognizers wrote for this part, by name, and the one written under its line (2026-11-01).
        var others: [String: String]? = nil
        var alternative: String? = nil
    }
}

@MainActor final class WholePieceTranscriber {
    private let legacy = FileTranscriber()

    func transcribe(_ url: URL, start: Date) async throws -> PieceTranscription {
        let speech = try await SpeechParts.sileroSpeechSeconds(url) ?? Self.speechSeconds(url)
        let text: String
        let method: String
        var heard: [TranscriptAssembler.Phrase] = []
        var others: [[String: String]] = []
        if let recognizer = LocalRecognizer.first, let parts = try? await recognizer.heard(url, with: LocalRecognizer.hearers) {
            // 2026-12-15: Cohere Transcribe 2, else parakeet, else Haas (LocalRecognizer); Apple's below
            // stays the fallback.
            heard = parts.map(\.phrase)
            others = parts.map(\.others)
            text = TranscriptAssembler.lines(heard, pieceStart: start, timeZone: .current)
            method = recognizer.rawValue
        } else if #available(macOS 26.0, *), await SpeechTranscriber.installedLocales.contains(where: { $0.identifier.hasPrefix("ja") }) {
            heard = try await Self.phrases(url)
            text = TranscriptAssembler.lines(heard, pieceStart: start, timeZone: .current)
            method = "speech-transcriber"
        } else {
            text = DaySession.clockLines(try await legacy.transcribe(url), start: start)
            method = "legacy-50s"
        }
        // The other recognizers' lines under the transcript's lines do not count as what was written.
        let characters = TranscriptCoverage.characters(in: text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasPrefix(TranscriptAssembler.alternativeMark) }.joined(separator: "\n"))
        let suspect: Bool
        if case .suspect = TranscriptCoverage.assess(speechSeconds: speech, characters: characters) { suspect = true } else { suspect = false }
        var result = PieceTranscription(text: text, speechSeconds: speech, characters: characters, method: method, suspect: suspect)
        result.status = speech == 0 && characters == 0 ? .noSpeech : (suspect || (speech > 0 && characters == 0) ? .needsReview : .success)
        result.phrases = heard.enumerated().map { index, phrase in
            PieceTranscription.Phrase(start: phrase.start, end: phrase.end, text: phrase.text, speaker: phrase.speaker,
                                      others: index < others.count && !others[index].isEmpty ? others[index] : nil, alternative: phrase.alternative)
        }
        result.engine = [method == LocalRecognizer.first?.rawValue ? LocalRecognizer.engineNote : method, SpeechParts.sileroTool != nil && FileManager.default.fileExists(atPath: SpeechParts.sileroModel.path)
                         ? "silero-v5.1.2" : "level-islands", "macOS " + ProcessInfo.processInfo.operatingSystemVersionString].joined(separator: "; ")
        result.transcribedAt = Date()
        return result
    }

    /// The second recognizer alone, as "[HH:mm] text" lines, for the readable record: Haas when parakeet wrote the
    /// transcript (2026-11-01), otherwise Apple's (also while Cohere writes it: Haas's role beyond fallback is
    /// undecided, 2026-12-15). Empty where neither is available.
    func secondText(_ url: URL, start: Date) async -> String {
        if let second = LocalRecognizer.second, let heard = try? await second.phrases(url) {
            return TranscriptAssembler.lines(heard, pieceStart: start, timeZone: .current)
        }
        return await appleText(url, start: start)
    }

    /// Apple's recognizer alone, as "[HH:mm] text" lines. Empty where Apple's Japanese model is not available.
    func appleText(_ url: URL, start: Date) async -> String {
        guard #available(macOS 26.0, *), await SpeechTranscriber.installedLocales.contains(where: { $0.identifier.hasPrefix("ja") }),
              let heard = try? await Self.phrases(url) else { return "" }
        return TranscriptAssembler.lines(heard, pieceStart: start, timeZone: .current)
    }

    /// Every phrase the recognizer settled on, with its time in the piece. The piece is cut at its quietest moments
    /// 30-50 s apart (SilenceCuts) and each part is transcribed as a whole: fed 10 minutes at once, the recognizer lost
    /// words at the edges of its own ~60 s windows (CER 18.0% against 3.8% when cut at pauses).
    @available(macOS 26.0, *)
    private static func phrases(_ url: URL) async throws -> [TranscriptAssembler.Phrase] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard file.length > 0, let all = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else { return [] }
        try file.read(into: all)
        guard let samples = all.floatChannelData?[0] else { return [] }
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
        var phrases: [TranscriptAssembler.Phrase] = []
        // 2026-10-28: parts from speech islands, at most 30 s, so no long silence stays inside a part (SpeechParts).
        for part in await SpeechParts.parts(of: url, levels: levels, minFrames: 150, maxFrames: 300) {
            let from = part.lowerBound, to = part.upperBound
            try Task.checkCancellation()
            let start = from * step, length = min(count, to * step) - start
            guard length > 0, let part = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length)) else { continue }
            part.frameLength = AVAudioFrameCount(length)
            for channel in 0..<Int(format.channelCount) {
                if let source = all.floatChannelData?[channel], let target = part.floatChannelData?[channel] {
                    memcpy(target, source + start, length * MemoryLayout<Float>.size)
                }
            }
            // 2026-10-28: the Watch records quietly; raising each part to a peak of 0.7 helped (CER 3.8% to 3.3%).
            if let first = part.floatChannelData?[0] {
                var peak: Float = 0
                for k in 0..<length { peak = max(peak, abs(first[k])) }
                let gain = LoudnessNormalizer.gain(peak: peak)
                for channel in 0..<Int(format.channelCount) {
                    if let data = part.floatChannelData?[channel] { for k in 0..<length { data[k] *= gain } }
                }
            }
            let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf")
            defer { try? FileManager.default.removeItem(at: temporary) }
            do { let writer = try AVAudioFile(forWriting: temporary, settings: format.settings); try writer.write(from: part) }
            let offset = Double(start) / format.sampleRate
            phrases += try await recognize(temporary).map {
                TranscriptAssembler.Phrase(start: $0.start + offset, end: $0.end + offset, text: $0.text)
            }
        }
        return phrases
    }

    @available(macOS 26.0, *)
    private static func recognize(_ url: URL) async throws -> [TranscriptAssembler.Phrase] {
        let transcriber = SpeechTranscriber(locale: Locale(identifier: "ja_JP"), transcriptionOptions: [],
                                            reportingOptions: [], attributeOptions: [.audioTimeRange])
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let file = try AVAudioFile(forReading: url)
        async let collected: [TranscriptAssembler.Phrase] = transcriber.results.reduce(into: []) { list, result in
            list.append(TranscriptAssembler.Phrase(start: result.range.start.seconds, end: result.range.end.seconds,
                                                   text: String(result.text.characters)))
        }
        if let last = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collected
    }

    /// Seconds that are at least 10 dB above the piece's quiet floor (its 10th percentile level): speech, in practice.
    /// Measured per piece because the room noise differs (2026-10-27: floors of -53 to -61 dBFS).
    static func speechSeconds(_ url: URL) throws -> Int {
        let file = try AVAudioFile(forReading: url)
        let rate = AVAudioFrameCount(max(1, file.processingFormat.sampleRate))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: rate) else { return 0 }
        var levels: [Float] = []
        while file.framePosition < file.length {
            try file.read(into: buffer, frameCount: rate)
            let count = Int(buffer.frameLength)
            guard count > 0, let samples = buffer.floatChannelData?[0] else { break }
            var sum: Float = 0
            for index in 0..<count { sum += samples[index] * samples[index] }
            levels.append(10 * log10(max(sum / Float(count), 1e-12)))
        }
        guard !levels.isEmpty else { return 0 }
        let floor = levels.sorted()[levels.count / 10]
        return TranscriptCoverage.speechSeconds(levels: levels, threshold: floor + 10)
    }
}
