import Foundation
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
    /// Loop repairs and route failures recorded while hearing this piece (2026-12-15): a broken route is
    /// written down here instead of silently falling back or dropping labels.
    var routeNotes: [String]? = nil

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
    /// One entrance (2026-12-15): VAD parts, diarization, Cohere. When Cohere or the VAD is not on this Mac
    /// this throws and the failure is shown; it does not silently fall back to another recognizer.
    func transcribe(_ url: URL, start: Date) async throws -> PieceTranscription {
        guard let recognizer = LocalRecognizer.first else {
            throw CalendarFlowError.message("Cohere Transcribe 2 がこのMacにありません。代替の認識には落とさず止めています(speech.cpp 0.14.0 とモデルの取得が必要です)。")
        }
        let speech = try await SpeechParts.sileroSpeechSeconds(url)
        let result = try await recognizer.heard(url)
        let heard = result.phrases
        let text = TranscriptAssembler.lines(heard, pieceStart: start, timeZone: .current)
        let method = recognizer.rawValue
        let characters = TranscriptCoverage.characters(in: text)
        let suspect: Bool
        if case .suspect = TranscriptCoverage.assess(speechSeconds: speech, characters: characters) { suspect = true } else { suspect = false }
        var piece = PieceTranscription(text: text, speechSeconds: speech, characters: characters, method: method, suspect: suspect)
        piece.status = speech == 0 && characters == 0 ? .noSpeech : (suspect || (speech > 0 && characters == 0) ? .needsReview : .success)
        piece.phrases = heard.map { phrase in
            PieceTranscription.Phrase(start: phrase.start, end: phrase.end, text: phrase.text, speaker: phrase.speaker)
        }
        piece.routeNotes = result.notes.isEmpty ? nil : result.notes
        piece.engine = [LocalRecognizer.engineNote, SpeechParts.vadNote,
                        "macOS " + ProcessInfo.processInfo.operatingSystemVersionString].joined(separator: "; ")
        piece.transcribedAt = Date()
        return piece
    }

    /// Haas alone, as "[HH:mm] text" lines: the proper-noun cross-check for the readable record (2026-12-15).
    /// It never writes the transcript. Empty when Haas is not on this Mac or the hearing fails; the caller
    /// records which (DaySession.makeClean).
    func secondText(_ url: URL, start: Date) async -> String {
        guard let second = LocalRecognizer.second, let heard = try? await second.phrases(url) else { return "" }
        return TranscriptAssembler.lines(heard, pieceStart: start, timeZone: .current)
    }

}
