import Foundation

/// The part of a recorded day to write out as one file (2026-11-01): the user asked for a whole day, or a start and an
/// end time, as one WAV or MP3. Pieces are cut to the range and laid end to end in recording order; time with no
/// recording (between pieces) is not filled.
public enum DayAudioRange {
    public struct Piece: Equatable, Sendable {
        public let id: UUID
        public let recordedAt: Date
        public let duration: TimeInterval
        public init(id: UUID, recordedAt: Date, duration: TimeInterval) { self.id = id; self.recordedAt = recordedAt; self.duration = duration }
    }
    /// Seconds `start..<end` of one piece.
    public struct Slice: Equatable, Sendable {
        public let id: UUID
        public let start: TimeInterval
        public let end: TimeInterval
        public init(id: UUID, start: TimeInterval, end: TimeInterval) { self.id = id; self.start = start; self.end = end }
    }

    /// What of each piece falls between `from` and `to`, in recording order.
    public static func slices(_ pieces: [Piece], from: Date, to: Date) -> [Slice] {
        guard from < to else { return [] }
        let ordered = pieces.enumerated().sorted { lhs, rhs in
            lhs.element.recordedAt == rhs.element.recordedAt ? lhs.offset < rhs.offset : lhs.element.recordedAt < rhs.element.recordedAt
        }
        var result: [Slice] = []
        for (_, piece) in ordered {
            guard piece.duration.isFinite, piece.duration > 0 else { continue }
            let start = max(0, from.timeIntervalSince(piece.recordedAt))
            let end = min(piece.duration, to.timeIntervalSince(piece.recordedAt))
            if end > start { result.append(Slice(id: piece.id, start: start, end: end)) }
        }
        return result
    }

    /// Seconds of audio the slices make.
    public static func seconds(_ slices: [Slice]) -> TimeInterval {
        slices.reduce(0) { $0 + ($1.end - $1.start) }
    }
}
