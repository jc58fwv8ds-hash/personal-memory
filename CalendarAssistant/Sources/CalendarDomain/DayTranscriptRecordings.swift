import Foundation

/// The day's memory reads the same transcript as the day screen (2026-10-27). It used to read only recordings opened
/// one by one in the older screen, so a day recorded on the Watch and transcribed in 日ごと never reached it.
extension DayTranscriptBook {
    /// Each transcribed piece as a recording for the day'"'"'s memory, oldest first.
    public static func recordings(of transcript: DayTranscript) -> [DayRecording] {
        transcript.pieces.compactMap { key, piece in
            guard let id = UUID(uuidString: key) ?? UUID(uuidString: key.uppercased()) else { return nil }
            guard !piece.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return DayRecording(id: id, startedAt: piece.start, transcript: piece.text)
        }
        .sorted { lhs, rhs in
            if lhs.startedAt != rhs.startedAt { return lhs.startedAt < rhs.startedAt }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
