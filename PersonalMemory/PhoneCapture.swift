import Foundation
import Combine
import SwiftUI
import UserNotifications
#if canImport(SessionDomain)
import SessionDomain
#endif

/// The iPhone as a second microphone (2026-11-04, the user: try it for a few days on the desk, give up if it does not
/// hold). The Watch's start and stop reach it by WatchConnectivity; it can also be started here. Its pieces stay in their
/// own folder and go to the "iPhone録音" subfolder of the shared folder, which the Mac's day record does not read, so a
/// day is not transcribed twice until the comparison says how to use them. Both devices stamp pieces with their own clock,
/// set by the system: close enough to pick the better one for a stretch, not to add the two signals.
@MainActor
final class PhoneCapture: ObservableObject {
    static let shared = PhoneCapture()
    static let followKey = "phoneCaptureFollowsWatch"
    static let subfolder = "iPhone録音"

    let recorder = WatchRecorder()
    @Published var followsWatch = UserDefaults.standard.object(forKey: PhoneCapture.followKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(followsWatch, forKey: Self.followKey) }
    }
    @Published private(set) var pieceCount = 0
    /// Told by the recorder's state a moment after the Watch asked, for the notification and the reply to the Watch.
    var onStatus: ((String) -> Void)?
    private var observers: [AnyCancellable] = []
    private var check: Task<Void, Never>?

    private init() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        recorder.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] in self?.objectWillChange.send() }.store(in: &observers)
        recorder.$lastRecording.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.refreshCount() }.store(in: &observers)
        refreshCount()
        Task { await recorder.restoreAfterLaunch() }
    }

    func start() { Task { await recorder.start() } }
    func stop() { recorder.stop() }

    /// A command from the Watch. iOS may refuse to start the microphone while the app is in the background; then the user
    /// is told, the recorder keeps retrying, and it starts when the app is opened.
    func watchAsked(record: Bool) {
        guard followsWatch else { onStatus?("iPhone の録音は連動していません"); return }
        guard record else { stop(); onStatus?("iPhone の録音を止めました"); return }
        start()
        check?.cancel()
        check = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, !Task.isCancelled else { return }
            if self.recorder.isRecording {
                self.onStatus?("iPhone も録音中")
            } else {
                self.onStatus?("iPhone の録音を始められません")
                let content = UNMutableNotificationContent()
                content.title = "iPhone の録音を始められませんでした"
                content.body = "このアプリを開くと始まります。Watch の録音は続いています。"
                try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "phone-capture", content: content, trigger: nil))
            }
        }
    }

    /// Finished pieces with their metadata, oldest first.
    func pieces() -> [(audio: URL, chunk: RecordingSession.Chunk)] {
        guard let directory = try? WatchRecorder.directory(),
              let names = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return [] }
        return names.filter { $0.pathExtension == "json" }.compactMap { metadata -> (audio: URL, chunk: RecordingSession.Chunk)? in
            let audio = metadata.deletingPathExtension().appendingPathExtension("m4a")
            guard FileManager.default.fileExists(atPath: audio.path), let data = try? Data(contentsOf: metadata),
                  let chunk = try? JSONDecoder().decode(RecordingSession.Chunk.self, from: data) else { return nil }
            return (audio, chunk)
        }.sorted { $0.chunk.start < $1.chunk.start }
    }

    private func refreshCount() { pieceCount = pieces().count }
}

/// The iPhone recording's place in the 録音 tab.
struct PhoneCaptureSection: View {
    @ObservedObject var capture = PhoneCapture.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(capture.recorder.isRecording ? "iPhone で録音中" : "iPhone のマイク", systemImage: "iphone")
                    .font(.headline)
                Spacer()
                Button(capture.recorder.wantsRecording ? "止める" : "録音する") {
                    capture.recorder.wantsRecording ? capture.stop() : capture.start()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("phone-record")
            }
            Toggle("Watch の開始・停止に合わせる", isOn: $capture.followsWatch).font(.subheadline)
            Text("\(capture.recorder.status) 保存済み \(capture.pieceCount) 区切り")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(10)
        .background(.bar)
    }
}
