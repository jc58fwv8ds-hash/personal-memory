import Foundation
import CalendarDomain

/// Every day redone with the best recognizer on this Mac, one after another (2026-11-23, the user: 「全て書き直してください」
/// after Haas became the transcript's recognizer). Hand corrections are kept, as in a single day's redo. Progress goes to
/// the screen and to transcribe-all.log beside the day records, so it can be followed without the window.
extension DaySession {
    static var allLog: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PersonalMemoryCalendar/transcribe-all.log")
    }

    func transcribeAllDays() {
        let all = days.filter { !audioDeleted($0) }
        run { [self] in
            log("始めました: \(all.count) 日、方式 \(Self.bestMethod)")
            for (index, day) in all.enumerated() {
                try Task.checkCancellation()
                log("\(index + 1)/\(all.count) 日目 \(day.day.formatted(date: .numeric, time: .omitted)) (\(day.pieces.count) 区切り)")
                try await transcribe(day, again: true)
                log("  \(message)")
            }
            message = "すべての日(\(all.count) 日)を書き直しました。"
            log(message)
        }
    }

    func log(_ line: String) {
        let text = "\(Date().formatted(date: .omitted, time: .standard)) \(line)\n"
        if let handle = try? FileHandle(forWritingTo: Self.allLog) {
            handle.seekToEndOfFile(); handle.write(Data(text.utf8)); try? handle.close()
        } else {
            try? text.write(to: Self.allLog, atomically: true, encoding: .utf8)
        }
    }
}
