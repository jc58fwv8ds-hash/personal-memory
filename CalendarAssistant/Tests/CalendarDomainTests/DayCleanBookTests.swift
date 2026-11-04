// Local Factory 課題 pm-clean-02 の見える試験と隠し試験(HarnessTasks/pm-clean-02)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate func tokyo() -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
fileprivate let morning = Date(timeIntervalSince1970: 1_793_058_300)   // 2026-10-27 08:45 Tokyo
fileprivate func book() -> DayCleanBook { DayCleanBook(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), calendar: tokyo()) }
fileprivate func piece(_ digest: String, _ paragraphs: [CleanParagraph] = [CleanParagraph(time: "08:45", text: "朝の打ち合わせ", needsCheck: false)],
           start: Date = morning) -> CleanPiece {
    CleanPiece(start: start, paragraphs: paragraphs, model: "qwen", sourceDigest: digest)
}

@Test fileprivate func aRecordIsSavedAndLoaded() throws {
    let book = book(), id = UUID()
    try book.record(piece("d1"), id: id, day: morning)
    #expect(try book.load(day: morning).pieces[id.uuidString] == piece("d1"))
    #expect(FileManager.default.fileExists(atPath: book.directory.appendingPathComponent("2026-10-27.clean.json").path))
}

@Test fileprivate func missingIncludesNewAndStalePieces() throws {
    let book = book(), a = UUID(), b = UUID(), c = UUID()
    try book.record(piece("d1"), id: a, day: morning)
    try book.record(piece("d2"), id: b, day: morning)
    #expect(try book.missing([(a, "d1"), (b, "changed"), (c, "d3")], day: morning) == [b, c])
}

@Test fileprivate func theDayReadsInTimeOrderWithMarks() {
    let clean = DayClean(pieces: [
        UUID().uuidString: piece("x", [CleanParagraph(time: "09:00", text: "在庫は4000本", needsCheck: true)], start: morning.addingTimeInterval(900)),
        UUID().uuidString: piece("y", [CleanParagraph(time: "08:45", text: "朝", needsCheck: false), CleanParagraph(time: "08:50", text: "移動", needsCheck: false)]),
    ])
    #expect(DayCleanBook.text(of: clean, timeZone: TimeZone(identifier: "Asia/Tokyo")!) == "[08:45] 朝\n[08:50] 移動\n[09:00] 在庫は4000本 (要確認)")
}

@Test fileprivate func holdoutNothingSavedIsEmpty() throws {
    #expect(try book().load(day: morning) == DayClean())
}

@Test fileprivate func holdoutRecordingAgainReplacesOnlyThatPiece() throws {
    let book = book(), a = UUID(), b = UUID()
    try book.record(piece("1"), id: a, day: morning)
    try book.record(piece("2"), id: b, day: morning)
    let day = try book.record(piece("3"), id: a, day: morning)
    #expect(day.pieces[a.uuidString]?.sourceDigest == "3")
    #expect(day.pieces[b.uuidString]?.sourceDigest == "2")
    #expect(try book.load(day: morning) == day)
}

@Test fileprivate func holdoutDaysAreSeparateFilesInTheCalendarsZone() throws {
    var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
    let book = DayCleanBook(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), calendar: utc)
    try book.record(piece("1"), id: UUID(), day: morning)   // 2026-10-26 23:45 UTC
    #expect(FileManager.default.fileExists(atPath: book.directory.appendingPathComponent("2026-10-26.clean.json").path))
}

@Test fileprivate func holdoutAnUnreadableFileThrowsAndIsNotReplaced() throws {
    let book = book()
    try FileManager.default.createDirectory(at: book.directory, withIntermediateDirectories: true)
    let file = book.directory.appendingPathComponent("2026-10-27.clean.json")
    try Data("broken".utf8).write(to: file)
    #expect(throws: (any Error).self) { try book.load(day: morning) }
    #expect(throws: (any Error).self) { try book.record(piece("1"), id: UUID(), day: morning) }
    #expect(throws: (any Error).self) { try book.missing([(UUID(), "1")], day: morning) }
    #expect(try String(contentsOf: file, encoding: .utf8) == "broken")
}

@Test fileprivate func holdoutSameStartIsOrderedByKeyAndEmptyIsEmpty() {
    let ids = [UUID(), UUID()].sorted { $0.uuidString < $1.uuidString }
    let clean = DayClean(pieces: [ids[1].uuidString: piece("b", [CleanParagraph(time: "08:45", text: "後", needsCheck: false)]),
                                  ids[0].uuidString: piece("a", [CleanParagraph(time: "08:45", text: "先", needsCheck: false)])])
    #expect(DayCleanBook.text(of: clean, timeZone: TimeZone(identifier: "Asia/Tokyo")!) == "[08:45] 先\n[08:45] 後")
    #expect(DayCleanBook.text(of: DayClean(), timeZone: .current) == "")
}

/// Added after the run (2026-10-28): the generated code formatted the calendar's midnight in the Mac's time zone.
/// A calendar east of the Mac shows it on any Mac west of UTC+14: 08:45 Tokyo on 10-27 is 13:45 on 10-27 in Kiritimati.
@Test fileprivate func holdoutAZoneEastOfTheMacKeepsItsOwnDay() throws {
    var east = Calendar(identifier: .gregorian); east.timeZone = TimeZone(identifier: "Pacific/Kiritimati")!
    let book = DayCleanBook(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), calendar: east)
    try book.record(piece("1"), id: UUID(), day: morning)
    #expect(FileManager.default.fileExists(atPath: book.directory.appendingPathComponent("2026-10-27.clean.json").path))
}
