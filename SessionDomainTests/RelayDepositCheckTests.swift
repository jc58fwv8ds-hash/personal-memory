// Local Factory 課題 pm-relay-04 の見える試験と隠し試験(HarnessTasks/pm-relay-04)。
import CryptoKit
import Foundation
import Testing
@testable import SessionDomain
fileprivate func depositTemp(_ name: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("deposit-\(name)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

fileprivate func depositPiece(_ bytes: String, in directory: URL, id: UUID = UUID()) throws -> (URL, RecordingSession.Chunk) {
    let data = Data(bytes.utf8)
    let audio = directory.appendingPathComponent(UUID().uuidString + ".m4a")
    try data.write(to: audio)
    let sum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let chunk = RecordingSession.Chunk(sessionID: UUID(), chunkID: id, sequence: 1, start: start,
        end: start.addingTimeInterval(10), duration: 10, checksum: sum, localState: "committed",
        transferState: "pending", boundary: .stop)
    return (audio, chunk)
}

fileprivate func unpacked(_ file: URL) throws -> (RecordingSession.Chunk, Data) {
    let out = try depositTemp("out").appendingPathComponent("a.m4a")
    let chunk = try ChunkTransferBundle.unpack(bundle: file, audioDestination: out)
    return (chunk, try Data(contentsOf: out))
}

@Test fileprivate func aDamagedFileIsReplaced() throws {
    let source = try depositTemp("src"), folder = try depositTemp("folder")
    let (audio, chunk) = try depositPiece("本物の音声", in: source)
    let target = folder.appendingPathComponent(chunk.chunkID.uuidString + ".pmchunk")
    try Data("途中で切れたファイル".utf8).write(to: target)
    let file = try RelayFolder.deposit(audio: audio, chunk: chunk, into: folder)
    #expect(file == target)
    let (back, data) = try unpacked(file)
    #expect(back == chunk)
    #expect(data == Data("本物の音声".utf8))
}

@Test fileprivate func aGoodFileIsKept() throws {
    let source = try depositTemp("src"), folder = try depositTemp("folder")
    let (audio, chunk) = try depositPiece("音声", in: source)
    let file = try RelayFolder.deposit(audio: audio, chunk: chunk, into: folder)
    let before = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
    Thread.sleep(forTimeInterval: 1.1)
    _ = try RelayFolder.deposit(audio: audio, chunk: chunk, into: folder)
    let after = try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
    #expect(before == after)
}

@Test fileprivate func holdoutAFileOfAnotherChunkUnderTheNameIsReplaced() throws {
    let source = try depositTemp("src"), folder = try depositTemp("folder")
    let id = UUID()
    let (audio, chunk) = try depositPiece("正しい", in: source, id: id)
    let (otherAudio, other) = try depositPiece("別の区切り", in: source)
    // A bundle whose metadata is another chunk, saved under this chunk's name.
    try ChunkTransferBundle.pack(audio: otherAudio, chunk: other, destination: folder.appendingPathComponent(id.uuidString + ".pmchunk"))
    let file = try RelayFolder.deposit(audio: audio, chunk: chunk, into: folder)
    #expect(try unpacked(file).0 == chunk)
}

@Test fileprivate func holdoutAnEmptyFileIsReplaced() throws {
    let source = try depositTemp("src"), folder = try depositTemp("folder")
    let (audio, chunk) = try depositPiece("音", in: source)
    FileManager.default.createFile(atPath: folder.appendingPathComponent(chunk.chunkID.uuidString + ".pmchunk").path, contents: Data())
    let file = try RelayFolder.deposit(audio: audio, chunk: chunk, into: folder)
    #expect(try unpacked(file).1 == Data("音".utf8))
}

@Test fileprivate func holdoutOnlyOneFileIsLeftInTheFolder() throws {
    let source = try depositTemp("src"), folder = try depositTemp("folder")
    let (audio, chunk) = try depositPiece("音", in: source)
    try Data("壊れ".utf8).write(to: folder.appendingPathComponent(chunk.chunkID.uuidString + ".pmchunk"))
    _ = try RelayFolder.deposit(audio: audio, chunk: chunk, into: folder)
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [chunk.chunkID.uuidString + ".pmchunk"])
}

@Test fileprivate func holdoutAWrongSourceStillFailsAndLeavesTheOldFile() throws {
    let source = try depositTemp("src"), folder = try depositTemp("folder")
    var (audio, chunk) = try depositPiece("音", in: source)
    let target = folder.appendingPathComponent(chunk.chunkID.uuidString + ".pmchunk")
    try Data("壊れ".utf8).write(to: target)
    chunk = RecordingSession.Chunk(sessionID: chunk.sessionID, chunkID: chunk.chunkID, sequence: 1, start: chunk.start, end: chunk.end,
                                   duration: 10, checksum: String(repeating: "0", count: 64), localState: "committed",
                                   transferState: "pending", boundary: .stop)
    #expect(throws: (any Error).self) { try RelayFolder.deposit(audio: audio, chunk: chunk, into: folder) }
    #expect(try Data(contentsOf: target) == Data("壊れ".utf8))
    _ = audio
}

@Test fileprivate func holdoutANewPieceIsWrittenAsBefore() throws {
    let source = try depositTemp("src"), folder = try depositTemp("folder")
    let (audio, chunk) = try depositPiece("新しい", in: source)
    let file = try RelayFolder.deposit(audio: audio, chunk: chunk, into: folder)
    #expect(try unpacked(file).0 == chunk)
}
