import Foundation

/// A recorded day played as one recording (2026-10-27): the pieces are laid end to end without the gaps between them,
/// and a position on that single timeline maps back to a piece and to the clock time it was recorded.
public struct DayTimeline: Equatable, Sendable {
    public struct Piece: Equatable, Sendable {
        public let id: UUID
        public let recordedAt: Date
        public let duration: TimeInterval
        public init(id: UUID, recordedAt: Date, duration: TimeInterval) { self.id = id; self.recordedAt = recordedAt; self.duration = duration }
    }
    public struct Segment: Equatable, Sendable {
        public let id: UUID
        public let recordedAt: Date
        public let duration: TimeInterval
        /// Where the piece starts on the day's timeline.
        public let offset: TimeInterval
    }
    public struct Position: Equatable, Sendable {
        public let index: Int
        public let offsetInPiece: TimeInterval
        /// When this moment was recorded.
        public let clock: Date
    }

    public let segments: [Segment]
    public let total: TimeInterval

    public init(pieces: [Piece]) {
        let valid = pieces.enumerated().filter { $0.element.duration.isFinite && $0.element.duration > 0 }
        let sorted = valid.sorted { a, b in
            if a.element.recordedAt != b.element.recordedAt { return a.element.recordedAt < b.element.recordedAt }
            return a.offset < b.offset
        }
        var offset: TimeInterval = 0
        var segs: [Segment] = []
        for item in sorted {
            segs.append(Segment(id: item.element.id, recordedAt: item.element.recordedAt, duration: item.element.duration, offset: offset))
            offset += item.element.duration
        }
        segments = segs
        total = offset
    }

    /// The piece and clock time at `time` seconds into the day; nil when there is nothing to play.
    public func locate(_ time: TimeInterval) -> Position? {
        guard !segments.isEmpty else { return nil }
        var t = time
        if !t.isFinite { t = 0 }
        if t < 0 { t = 0 }
        if t > total { t = total }
        if t == total {
            guard let last = segments.last else { return nil }
            return Position(index: segments.count - 1, offsetInPiece: last.duration, clock: last.recordedAt + last.duration)
        }
        for (i, seg) in segments.enumerated() {
            if t >= seg.offset && t < seg.offset + seg.duration {
                let offsetInPiece = t - seg.offset
                return Position(index: i, offsetInPiece: offsetInPiece, clock: seg.recordedAt + offsetInPiece)
            }
        }
        return nil
    }

    /// Where a piece starts on the timeline.
    public func start(of id: UUID) -> TimeInterval? {
        segments.first(where: { $0.id == id })?.offset
    }

    /// Where to start playing to hear what was recorded at `clock` (2026-11-01): nil when there is nothing to play.
    /// Inside a piece it is that moment; before the first piece or in a gap between pieces, the start of the next piece;
    /// after the last piece ends, `total`.
    public func offset(at clock: Date) -> TimeInterval? {
        guard !segments.isEmpty else { return nil }
        for seg in segments {
            if clock < seg.recordedAt {
                return seg.offset
            }
            if clock < seg.recordedAt + seg.duration {
                return seg.offset + (clock.timeIntervalSince(seg.recordedAt))
            }
        }
        return total
    }
}
