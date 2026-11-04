import Foundation

/// Whether a recording session reached this device whole (2026-10-29). SHA-256 proves a piece is not damaged; it
/// cannot show a piece that never arrived, or audio the Watch never wrote. Pieces carry their session, sequence,
/// wall-clock start and end and, when known, the seconds of audio actually written and why they ended.
public enum SessionAudit {
    public struct Piece: Equatable, Sendable {
        public let sequence: Int
        public let start: Date
        public let end: Date
        /// Seconds of audio in the file; nil when not known here.
        public let duration: TimeInterval?
        /// True when the piece ended the session (stop, interruption…); false for a 10-minute rollover; nil when not known.
        public let endsSession: Bool?
        public init(sequence: Int, start: Date, end: Date, duration: TimeInterval?, endsSession: Bool?) {
            self.sequence = sequence; self.start = start; self.end = end; self.duration = duration; self.endsSession = endsSession
        }
    }
    public enum Gap: Equatable, Sendable {
        /// Wall time inside one piece that has no audio (seconds).
        case withinPiece(sequence: Int, seconds: TimeInterval)
        /// Wall time between a piece and the next one (seconds).
        case betweenPieces(after: Int, seconds: TimeInterval)
    }
    public struct Report: Equatable, Sendable {
        /// Sequence numbers below the highest one that did not arrive.
        public var missing: [Int]
        /// True when the highest piece is known to end the session, so nothing should follow it.
        public var closed: Bool
        public var gaps: [Gap]
        public init(missing: [Int], closed: Bool, gaps: [Gap]) { self.missing = missing; self.closed = closed; self.gaps = gaps }
    }

    public static func audit(_ pieces: [Piece], tolerance: TimeInterval = 2) -> Report {
        var seen = Set<Int>()
        var valid: [Piece] = []
        for piece in pieces where piece.sequence >= 1 {
            if seen.insert(piece.sequence).inserted { valid.append(piece) }
        }
        guard let maxSequence = valid.map(\.sequence).max() else {
            return Report(missing: [], closed: false, gaps: [])
        }
        let present = Set(valid.map(\.sequence))
        let missing = (1...maxSequence).filter { !present.contains($0) }
        let closed = valid.first(where: { $0.sequence == maxSequence })?.endsSession == true
        var gaps: [Gap] = []
        for piece in valid.sorted(by: { $0.sequence < $1.sequence }) {
            if let duration = piece.duration {
                let within = (piece.end.timeIntervalSince(piece.start)) - duration
                if within > tolerance { gaps.append(.withinPiece(sequence: piece.sequence, seconds: within)) }
            }
            if let next = valid.first(where: { $0.sequence == piece.sequence + 1 }) {
                let between = next.start.timeIntervalSince(piece.end)
                if between > tolerance { gaps.append(.betweenPieces(after: piece.sequence, seconds: between)) }
            }
        }
        return Report(missing: missing, closed: closed, gaps: gaps)
    }
}
