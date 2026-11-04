// Local Factory 課題 pm-edit-01 の見える試験と隠し試験(HarnessTasks/pm-edit-01)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate func editBook() throws -> DayTranscriptBook {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("edit-\(UUID().uuidString)")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
    return DayTranscriptBook(directory: folder, calendar: calendar)
}

fileprivate let editDay = Date(timeIntervalSince1970: 1_800_000_000)

@Test fileprivate func aCorrectionIsMarkedAndKeptFromRedoing() throws {
    let book = try editBook()
    let a = UUID(), b = UUID()
    try book.record("在庫番号で500", piece: a, start: editDay, day: editDay)
    try book.record("在庫なんぼで500", piece: a, start: editDay, day: editDay, edited: true)
    try book.record("そうですね", piece: b, start: editDay.addingTimeInterval(600), day: editDay)
    #expect(try book.load(day: editDay).pieces[a.uuidString]?.edited == true)
    #expect(try book.redoable([a, b], day: editDay) == [b])
}

@Test fileprivate func recognizerTextIsNotMarked() throws {
    let book = try editBook()
    let a = UUID()
    try book.record("こんにちは", piece: a, start: editDay, day: editDay)
    #expect(try book.load(day: editDay).pieces[a.uuidString]?.edited == nil)
}

@Test fileprivate func holdoutPiecesWithoutTextCanBeTranscribed() throws {
    let book = try editBook()
    let a = UUID(), b = UUID()
    try book.record("直した", piece: b, start: editDay, day: editDay, edited: true)
    #expect(try book.redoable([a, b], day: editDay) == [a])
}

@Test fileprivate func holdoutTheGivenOrderIsKept() throws {
    let book = try editBook()
    let a = UUID(), b = UUID(), c = UUID()
    #expect(try book.redoable([c, a, b], day: editDay) == [c, a, b])
}

@Test fileprivate func holdoutAFileFromBeforeHasNoMark() throws {
    let book = try editBook()
    let a = UUID()
    try FileManager.default.createDirectory(at: book.directory, withIntermediateDirectories: true)
    let json = #"{"pieces":{"\#(a.uuidString)":{"start":0,"text":"前の形式"}}}"#
    try Data(json.utf8).write(to: book.directory.appendingPathComponent("2027-01-15.transcript.json"))
    #expect(try book.load(day: editDay).pieces[a.uuidString]?.edited == nil)
    #expect(try book.redoable([a], day: editDay) == [a])
}

@Test fileprivate func holdoutSavingAgainWithoutTheMarkClearsIt() throws {
    let book = try editBook()
    let a = UUID()
    try book.record("直した", piece: a, start: editDay, day: editDay, edited: true)
    try book.record("認識し直した", piece: a, start: editDay, day: editDay)
    #expect(try book.load(day: editDay).pieces[a.uuidString]?.edited == nil)
}

@Test fileprivate func holdoutTheCorrectedTextIsTrimmed() throws {
    let book = try editBook()
    let a = UUID()
    try book.record("  直した \n", piece: a, start: editDay, day: editDay, edited: true)
    #expect(try book.load(day: editDay).pieces[a.uuidString] == PieceTranscript(start: editDay, text: "直した", edited: true))
}
