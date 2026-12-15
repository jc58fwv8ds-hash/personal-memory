import Foundation
import CalendarDomain
import SessionDomain

/// The iPhone's own recordings of the times the Watch recorded (the shared folder's 「iPhone録音」, since 2026-11-04), kept
/// apart from the Watch's pieces so a day is not listed or transcribed twice. Each iPhone piece is transcribed once and
/// kept in PhoneCoverage; the day's text takes, per stretch, the device that heard more (MicChoice, 2026-11-23).
@MainActor final class PhoneRecordings {
    static let shared = PhoneRecordings()
    let workspace: SessionChunkWorkspace
    let coverageDirectory: URL
    private(set) var receipts: [SessionChunkReceipt] = []

    init(base: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PersonalMemoryCalendar")) {
        workspace = SessionChunkWorkspace(root: base.appendingPathComponent("PhoneChunks"))
        coverageDirectory = base.appendingPathComponent("PhoneCoverage")
        receipts = (try? workspace.receipts()) ?? []
    }

    /// Verifies and saves one `<chunkID>.pmchunk` from the 「iPhone録音」 folder.
    func importBundle(_ bundle: URL) throws {
        let name = bundle.lastPathComponent
        guard name.hasSuffix(".pmchunk"), let id = UUID(uuidString: String(name.dropLast(".pmchunk".count))) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: temporary) }
        let chunk = try ChunkTransferBundle.unpack(bundle: bundle, audioDestination: temporary)
        guard chunk.chunkID == id else { throw CocoaError(.fileReadCorruptFile) }
        _ = try workspace.importChunk(audio: temporary, metadata: chunk)
        receipts = try workspace.receipts()
    }

    func audioURL(for receipt: SessionChunkReceipt) -> URL {
        workspace.root.appendingPathComponent("Audio/\(receipt.recordingHash).m4a")
    }

    /// iPhone pieces sharing at least a minute with `start`–`end`.
    func overlapping(_ start: Date, _ end: Date) -> [SessionChunkReceipt] {
        receipts.filter { min($0.end, end).timeIntervalSince(max($0.start, start)) >= 60 && !workspace.isRetired($0.chunkID) }
    }

    func saved(_ id: UUID) -> PieceTranscription? {
        (try? Data(contentsOf: coverageDirectory.appendingPathComponent(id.uuidString + ".json")))
            .flatMap { try? JSONDecoder().decode(PieceTranscription.self, from: $0) }
    }

    func save(_ value: PieceTranscription, _ id: UUID) throws {
        try FileManager.default.createDirectory(at: coverageDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: coverageDirectory.appendingPathComponent(id.uuidString + ".json"), options: .atomic)
    }
}
