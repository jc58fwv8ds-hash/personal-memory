import Foundation

/// One piece's readable record and what it was made from.
public struct CleanPiece: Codable, Equatable, Sendable {
    public var start: Date
    public var paragraphs: [CleanParagraph]
    public var model: String
    /// Identifies the transcripts it was written from: a re-transcribed piece needs a new record.
    public var sourceDigest: String
    public init(start: Date, paragraphs: [CleanParagraph], model: String, sourceDigest: String) {
        self.start = start; self.paragraphs = paragraphs; self.model = model; self.sourceDigest = sourceDigest
    }
}

public struct DayClean: Codable, Equatable, Sendable {
    /// Keyed by the piece's chunk ID (`uuidString`).
    public var pieces: [String: CleanPiece]
    public init(pieces: [String: CleanPiece] = [:]) { self.pieces = pieces }
}

/// The day's readable records, next to the transcripts and never replacing them (2026-10-28):
/// `<yyyy-MM-dd>.clean.json` in `directory`, the day in `calendar`'s time zone.
public struct DayCleanBook: Sendable {
    public let directory: URL
    public let calendar: Calendar
    public init(directory: URL, calendar: Calendar) { self.directory = directory; self.calendar = calendar }

    private func fileURL(day: Date) -> URL {
        // The day in the calendar's time zone, formatted in that zone (the generated code used the Mac's zone).
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return directory.appendingPathComponent(formatter.string(from: day) + ".clean.json")
    }

    public func load(day: Date) throws -> DayClean {
        let url = fileURL(day: day)
        guard FileManager.default.fileExists(atPath: url.path) else { return DayClean() }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(DayClean.self, from: data)
    }

    @discardableResult
    public func record(_ piece: CleanPiece, id: UUID, day: Date) throws -> DayClean {
        var clean = try load(day: day)
        clean.pieces[id.uuidString] = piece
        let url = fileURL(day: day)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(clean)
        try data.write(to: url, options: .atomic)
        return clean
    }

    /// Pieces with no record, or whose record was made from other transcripts, in the given order.
    public func missing(_ digests: [(id: UUID, digest: String)], day: Date) throws -> [UUID] {
        let clean = try load(day: day)
        return digests.compactMap { entry in
            guard let piece = clean.pieces[entry.id.uuidString] else { return entry.id }
            return piece.sourceDigest == entry.digest ? nil : entry.id
        }
    }

    /// The records made from the transcripts the pieces have now: `digests` maps a piece's ID (`uuidString`) to the
    /// digest of its current transcript. A record whose piece is not in `digests`, or whose `sourceDigest` differs, is
    /// left out (the file keeps it).
    public static func current(_ clean: DayClean, digests: [String: String]) -> DayClean {
        var pieces: [String: CleanPiece] = [:]
        for (id, piece) in clean.pieces {
            guard let digest = digests[id], piece.sourceDigest == digest else { continue }
            pieces[id] = piece
        }
        return DayClean(pieces: pieces)
    }

    /// The day's records to read: "[HH:mm] text" per paragraph, marked "(要確認)" when it needs a check.
    public static func text(of clean: DayClean, timeZone: TimeZone) -> String {
        let sorted = clean.pieces.sorted { lhs, rhs in
            if lhs.value.start != rhs.value.start { return lhs.value.start < rhs.value.start }
            return lhs.key < rhs.key
        }
        var lines: [String] = []
        for (_, piece) in sorted {
            for p in piece.paragraphs {
                var line = "[\(p.time)] \(p.text)"
                if p.needsCheck { line += " (要確認)" }
                lines.append(line)
            }
        }
        return lines.joined(separator: "\n")
    }

    /// The day to read in the 清書 view (2026-11-01): every piece that has transcript text, oldest first. A piece with a
    /// record in `clean` (with paragraphs) reads as `text(of:)` reads it; any other piece reads as its transcript, after
    /// the line "(清書なし・書き起こしのまま)", so a piece the user corrected by hand does not vanish.
    public static func readable(_ clean: DayClean, transcript: DayTranscript, timeZone: TimeZone) -> String {
        let sorted = transcript.pieces
            .filter { !$0.value.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { lhs, rhs in
                if lhs.value.start != rhs.value.start { return lhs.value.start < rhs.value.start }
                return lhs.key < rhs.key
            }
        var blocks: [String] = []
        for (id, piece) in sorted {
            if let record = clean.pieces[id], !record.paragraphs.isEmpty {
                blocks.append(text(of: DayClean(pieces: [id: record]), timeZone: timeZone))
            } else {
                let transcriptText = DayTranscriptBook.text(of: DayTranscript(pieces: [id: piece]), timeZone: timeZone)
                blocks.append("(清書なし・書き起こしのまま)\n" + transcriptText)
            }
        }
        return blocks.joined(separator: "\n")
    }
}
