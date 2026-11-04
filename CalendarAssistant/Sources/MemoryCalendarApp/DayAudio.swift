import Foundation
import AVFoundation
import Observation
import CalendarDomain

/// A recorded day heard as one recording, and written out as one file (2026-11-01).
///
/// The user asked to play the day in the app as if it were one recording without making a file (2026-10-27), and to
/// write a whole day, or a start and an end time, as one WAV or MP3 (2026-10-31). The day's 10-minute pieces on this
/// Mac are laid end to end in an AVMutableComposition; time with no recording between pieces is skipped, and
/// DayTimeline maps a position back to the clock time it was recorded. Pieces deleted from this Mac are left out.
/// macOS cannot write MP3, so MP3 needs Homebrew's lame; WAV and M4A need nothing else.
@MainActor @Observable final class DayAudio {
    enum Format: String, CaseIterable, Identifiable {
        case mp3 = "MP3", wav = "WAV", m4a = "M4A"
        var id: String { rawValue }
        var fileExtension: String { rawValue.lowercased() }
    }

    static let lame = ["/opt/homebrew/bin/lame", "/usr/local/bin/lame"].first { FileManager.default.isExecutableFile(atPath: $0) }

    private(set) var day: Date?
    private(set) var timeline = DayTimeline(pieces: [])
    private(set) var position: TimeInterval = 0
    private(set) var playing = false
    private(set) var exporting = false
    var message = ""
    private var player: AVPlayer?
    private var observer: Any?
    private var files: [UUID: URL] = [:]
    private var durations: [UUID: TimeInterval] = [:]

    var clock: Date? { timeline.locate(position)?.clock }

    /// Reads the length of each piece that still has audio and prepares the day for playing. Nothing is played yet.
    func load(day: Date, pieces: [(id: UUID, start: Date, url: URL)]) async {
        guard self.day != day else { return }
        stop()
        self.day = day
        files = [:]; durations = [:]
        var timed: [DayTimeline.Piece] = []
        for piece in pieces where FileManager.default.fileExists(atPath: piece.url.path) {
            guard let duration = try? await AVURLAsset(url: piece.url).load(.duration).seconds, duration.isFinite, duration > 0 else { continue }
            files[piece.id] = piece.url
            durations[piece.id] = duration
            timed.append(DayTimeline.Piece(id: piece.id, recordedAt: piece.start, duration: duration))
        }
        guard self.day == day else { return }
        timeline = DayTimeline(pieces: timed)
        position = 0
        message = timed.count < pieces.count ? "音声の無い区切り(削除済みなど)が\(pieces.count - timed.count)件あり、飛ばします。" : ""
    }

    func toggle() {
        if playing { player?.pause(); playing = false; return }
        if let player { player.play(); playing = true; return }
        playing = true
        Task {
            guard let composition = try? await compose(timeline.segments.map { ($0.id, 0, $0.duration) }) else {
                message = "この日の音声を開けませんでした。"; playing = false; return
            }
            let player = AVPlayer(playerItem: AVPlayerItem(asset: composition))
            observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.position = time.seconds
                    if self.timeline.total > 0, time.seconds >= self.timeline.total - 0.25 { self.playing = false }
                }
            }
            self.player = player
            if position > 0 { seek(to: position) }
            if playing { player.play() }
        }
    }

    func seek(to seconds: TimeInterval) {
        position = min(max(0, seconds), timeline.total)
        player?.seek(to: CMTime(seconds: position, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func skip(_ seconds: TimeInterval) { seek(to: position + seconds) }

    /// Plays from what was recorded at `clock`; a time with no recording starts the next piece (2026-11-01).
    func play(from clock: Date) {
        guard let offset = timeline.offset(at: clock) else { return }
        seek(to: offset)
        if !playing { toggle() }
    }

    func seek(toPiece id: UUID) {
        if let offset = timeline.start(of: id) { seek(to: offset) }
    }

    func stop() {
        player?.pause()
        if let observer { player?.removeTimeObserver(observer) }
        observer = nil; player = nil; playing = false; position = 0
    }

    /// Writes what was recorded between `from` and `to` as one file at `destination`. Time with no recording is skipped.
    func export(from: Date, to: Date, format: Format, destination: URL) {
        let pieces = timeline.segments.map { DayAudioRange.Piece(id: $0.id, recordedAt: $0.recordedAt, duration: $0.duration) }
        let slices = DayAudioRange.slices(pieces, from: from, to: to)
        guard !slices.isEmpty else { message = "その時間には録音がありません。"; return }
        if format == .mp3, Self.lame == nil { message = "MP3 には lame が要ります(brew install lame)。WAV か M4A を選んでください。"; return }
        exporting = true
        message = "書き出しています(\(Self.length(DayAudioRange.seconds(slices))))。このMacの中だけで行います。"
        Task {
            defer { exporting = false }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: folder) }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let m4a = folder.appendingPathComponent("day.m4a")
                guard let session = AVAssetExportSession(asset: try await compose(slices.map { ($0.id, $0.start, $0.end) }),
                                                         presetName: AVAssetExportPresetAppleM4A) else {
                    throw CalendarFlowError.message("書き出しを始められませんでした。")
                }
                session.outputURL = m4a
                session.outputFileType = .m4a
                await session.export()
                guard session.status == .completed else {
                    throw CalendarFlowError.message("書き出せませんでした。\(session.error.map { String(describing: $0) } ?? "")")
                }
                let result: URL
                switch format {
                case .m4a:
                    result = m4a
                case .wav:
                    result = folder.appendingPathComponent("day.wav")
                    _ = try await SpeechParts.run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16", m4a.path, result.path])
                case .mp3:
                    let wav = folder.appendingPathComponent("day.wav")
                    result = folder.appendingPathComponent("day.mp3")
                    _ = try await SpeechParts.run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16", m4a.path, wav.path])
                    // Mono speech: variable bit rate around 64-80 kbps keeps voices clear at about 30 MB an hour.
                    _ = try await SpeechParts.run(Self.lame!, ["--quiet", "-V", "6", wav.path, result.path])
                }
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.trashItem(at: destination, resultingItemURL: nil)
                }
                try FileManager.default.moveItem(at: result, to: destination)
                message = "\(destination.lastPathComponent) に書き出しました(\(Self.length(DayAudioRange.seconds(slices)))、録音の無い時間は詰めています)。"
            } catch {
                message = error.localizedDescription
            }
        }
    }

    /// The pieces' seconds `start..<end`, laid end to end.
    private func compose(_ parts: [(id: UUID, start: TimeInterval, end: TimeInterval)]) async throws -> AVMutableComposition {
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw CalendarFlowError.message("音声の合成を作れませんでした。")
        }
        var at = CMTime.zero
        for part in parts {
            // The asset is kept until its track is inserted: released early, the insert failed with AVFoundation -11800.
            guard let url = files[part.id] else { continue }
            let asset = AVURLAsset(url: url)
            guard let source = try await asset.loadTracks(withMediaType: .audio).first else { continue }
            // The asset's length and its track's can differ by the encoder's priming; stay inside the track.
            let range = CMTimeRange(start: CMTime(seconds: part.start, preferredTimescale: 48_000),
                                    end: CMTime(seconds: part.end, preferredTimescale: 48_000)).intersection(try await source.load(.timeRange))
            guard !range.isEmpty else { continue }
            try track.insertTimeRange(range, of: source, at: at)
            withExtendedLifetime(asset) {}
            at = at + range.duration
        }
        return composition
    }

    static func length(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return minutes >= 60 ? "\(minutes / 60)時間\(minutes % 60)分" : "\(minutes)分\(Int(seconds) % 60)秒"
    }
}
