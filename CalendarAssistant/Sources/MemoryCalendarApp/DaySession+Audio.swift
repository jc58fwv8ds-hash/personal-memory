import Foundation
import CalendarDomain
import SessionDomain

/// Deleting a day's audio everywhere but the Watch, and the per-piece transcription record (2026-10-27).
extension DaySession {
    /// Moves the day's audio on this Mac to the Trash. Transcript, suggestions and receipts stay; the iPhone and the
    /// shared folder keep their copies.
    func deleteAudio() {
        guard let day else { return }
        run { [self] in
            let ids = Set(day.pieces.map(\.chunkID))
            let moved = try receiver.retireAudio(of: ids)
            // The older single-recording screen may have kept its own copy of these pieces.
            for hash in Set(day.pieces.map(\.recordingHash)) {
                if let copy = try? recordings.audioURL(hash), FileManager.default.fileExists(atPath: copy.path) {
                    try FileManager.default.trashItem(at: copy, resultingItemURL: nil)
                }
            }
            // 2026-10-27: the shared folder's copies go to the Trash too, and a mark tells the iPhone to delete its own.
            let shared = try shareDeletions(day.pieces.map(\.chunkID))
            message = DeletionNotice.done(mac: moved, shared: shared, sharedFolder: Self.hasSharedFolder)
        }
    }

    /// Pieces deleted on this Mac before deletions reached the shared folder (the Mac app of 2026-10-26 deleted only its
    /// own copy): mark them now so the iPhone deletes its copy too. Called when the screen opens.
    func shareEarlierDeletions() {
        let done = Set(UserDefaults.standard.stringArray(forKey: Self.sharedKey) ?? [])
        let pending = receiver.savedChunks.map(\.chunkID).filter { receiver.isRetired($0) && !done.contains($0.uuidString) }
        guard !pending.isEmpty else { return }
        do {
            let moved = try shareDeletions(pending)
            message = "以前このMacで削除した音声\(pending.count)件を、共有フォルダ(\(moved)件)とiPhoneからも消すようにしました。"
        } catch { message = "以前削除した音声を共有フォルダに伝えられませんでした。\(error.localizedDescription)" }
    }

    static let sharedKey = "retiredShared"

    /// Whether a shared folder is set: without one, deletions cannot reach the iPhone (2026-11-01).
    static var hasSharedFolder: Bool { UserDefaults.standard.string(forKey: "relayFolderPath") != nil }

    /// Moves the shared folder's copies to the Trash and leaves the marks the iPhone reads; remembers what was shared.
    func shareDeletions(_ ids: [UUID]) throws -> Int {
        guard let path = UserDefaults.standard.string(forKey: "relayFolderPath") else { return 0 }
        let moved = try RelayFolder.retire(ids, in: URL(fileURLWithPath: path, isDirectory: true)) {
            try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
        }
        let done = Set(UserDefaults.standard.stringArray(forKey: Self.sharedKey) ?? []).union(ids.map(\.uuidString))
        UserDefaults.standard.set(Array(done), forKey: Self.sharedKey)
        return moved
    }

    func coverageFile(_ day: Date) -> URL {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX"); format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = .current; format.dateFormat = "yyyy-MM-dd"
        return coverageDirectory.appendingPathComponent(format.string(from: day) + ".json")
    }

    func loadCoverage(_ day: Date) -> [String: PieceTranscription] {
        (try? JSONDecoder().decode([String: PieceTranscription].self, from: Data(contentsOf: coverageFile(day)))) ?? [:]
    }

    func saveCoverage(_ day: Date) throws { try saveCoverage(coverage, day) }

    func saveCoverage(_ value: [String: PieceTranscription], _ day: Date) throws {
        try FileManager.default.createDirectory(at: coverageDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: coverageFile(day), options: .atomic)
    }
}
