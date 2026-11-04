import Foundation
import CalendarDomain
import SessionDomain

/// Whether the day's recording sessions reached this Mac whole (2026-10-29, integrated instructions P0-3). The Mac's
/// receipts have each piece's session, sequence and clock times; pieces that arrived from 2026-10-29 also keep the Watch's
/// record (audio seconds written, how the piece ended), so missing audio inside a piece and an unfinished session show too.
extension DaySession {
    var auditNotes: [String] {
        guard let day else { return [] }
        let clock = { (date: Date) in date.formatted(date: .omitted, time: .shortened) }
        var notes: [String] = []
        for (_, pieces) in Dictionary(grouping: day.pieces, by: \.sessionID).sorted(by: { ($0.value.map(\.start).min() ?? .distantPast) < ($1.value.map(\.start).min() ?? .distantPast) }) {
            let report = SessionAudit.audit(pieces.map { piece in
                let record = receiver.chunkRecord(piece.chunkID)
                return SessionAudit.Piece(sequence: piece.sequence, start: piece.start, end: piece.end, duration: record?.duration,
                                          endsSession: record.map { $0.boundary != .rollover })
            })
            let first = clock(pieces.map(\.start).min() ?? day.day)
            if !report.missing.isEmpty {
                notes.append("\(first)からの録音: \(report.missing.count)個の区切りがこのMacに届いていません(番号 \(report.missing.map(String.init).joined(separator: "、")))。")
            }
            for gap in report.gaps {
                switch gap {
                case let .betweenPieces(after, seconds):
                    if let piece = pieces.first(where: { $0.sequence == after }) {
                        notes.append("\(clock(piece.end))のあと約\(Int(seconds / 60))分\(Int(seconds) % 60)秒、録音がありません。")
                    }
                case let .withinPiece(sequence, seconds):
                    if let piece = pieces.first(where: { $0.sequence == sequence }) {
                        notes.append("\(clock(piece.start))からの区切りの中で約\(Int(seconds))秒、音が記録されていません。")
                    }
                }
            }
            let known = pieces.compactMap { receiver.chunkRecord($0.chunkID) }
            if !known.isEmpty, known.count == pieces.count, !report.closed,
               let last = pieces.max(by: { $0.sequence < $1.sequence }), Date().timeIntervalSince(last.end) > 3600 {
                notes.append("\(first)からの録音: 最後の区切り(\(clock(last.end))まで)のあとがまだ届いていない可能性があります。")
            }
        }
        return notes
    }
}
