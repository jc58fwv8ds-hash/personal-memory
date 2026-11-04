import SwiftUI
import AppKit
import UniformTypeIdentifiers
import CalendarDomain
import SessionDomain

/// Play the chosen day as one recording, and write the day or a part of it out as one file (2026-11-01).
struct DayAudioBar: View {
    @Bindable var audio: DayAudio
    let day: RecordingDay<SessionChunkReceipt>
    /// In the transcript editor: only the playing controls (2026-11-01).
    var compact = false
    @State private var exporting = false
    @State private var from = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Button(audio.playing ? "一時停止" : "この日を再生", systemImage: audio.playing ? "pause.fill" : "play.fill") { audio.toggle() }
                    .buttonStyle(.borderedProminent).tint(.indigo)
                    .disabled(audio.timeline.total == 0)
                Text(audio.clock.map { $0.formatted(date: .omitted, time: .standard) } ?? "--:--:--")
                    .monospacedDigit().font(.title3)
                Text("\(DayAudio.length(audio.position)) / \(DayAudio.length(audio.timeline.total))")
                    .monospacedDigit().font(.caption).foregroundStyle(.secondary)
                Button("10秒戻る", systemImage: "gobackward.10") { audio.skip(-10) }.labelStyle(.iconOnly)
                    .disabled(audio.timeline.total == 0)
                Button("10秒進む", systemImage: "goforward.10") { audio.skip(10) }.labelStyle(.iconOnly)
                    .disabled(audio.timeline.total == 0)
                Spacer()
                DatePicker("", selection: $from, in: day.start...day.end, displayedComponents: .hourAndMinute)
                    .labelsHidden().fixedSize()
                // The picker shows hours and minutes but keeps the seconds of the time it started from (8:34:52 → 11:25:52):
                // play from the start of the chosen minute, as the transcript's "[11:25]" means.
                Button("この時刻から") { audio.play(from: Calendar.current.dateInterval(of: .minute, for: from)?.start ?? from) }
                    .disabled(audio.timeline.total == 0)
                if !compact {
                    Button("書き出す…", systemImage: "square.and.arrow.up") { exporting = true }
                        .disabled(audio.timeline.total == 0 || audio.exporting)
                }
            }
            Slider(value: Binding(get: { audio.position }, set: { audio.seek(to: $0) }), in: 0...max(audio.timeline.total, 1))
                .disabled(audio.timeline.total == 0)
            if !compact {
                Text("録音の無い時間(区切りの間)は詰めて、1本の録音として再生します。上の時刻は、今聞いている音を録った時刻です。時刻を選んで「この時刻から」で、その時刻から再生します。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !audio.message.isEmpty {
                Text(audio.message).font(.callout).textSelection(.enabled)
            }
        }
        .padding(12).background(.indigo.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
        .sheet(isPresented: $exporting) { ExportSheet(audio: audio, day: day, shown: $exporting) }
        .onAppear { from = audio.clock ?? day.start }
    }
}

private struct ExportSheet: View {
    let audio: DayAudio
    let day: RecordingDay<SessionChunkReceipt>
    @Binding var shown: Bool
    @State private var whole = true
    @State private var from = Date()
    @State private var to = Date()
    @State private var format: DayAudio.Format = DayAudio.lame == nil ? .wav : .mp3

    var body: some View {
        Form {
            Text("\(day.day.formatted(date: .long, time: .omitted))の音声を1つのファイルに書き出す").font(.headline)
            Picker("範囲", selection: $whole) {
                Text("一日分(\(day.start.formatted(date: .omitted, time: .shortened))〜\(day.end.formatted(date: .omitted, time: .shortened)))").tag(true)
                Text("時刻を指定").tag(false)
            }.pickerStyle(.radioGroup)
            if !whole {
                DatePicker("開始", selection: $from, in: day.start...day.end, displayedComponents: .hourAndMinute)
                DatePicker("終了", selection: $to, in: day.start...day.end, displayedComponents: .hourAndMinute)
            }
            Picker("形式", selection: $format) {
                ForEach(DayAudio.Format.allCases) { format in
                    Text(format == .mp3 && DayAudio.lame == nil ? "MP3(lame が必要)" : format.rawValue).tag(format)
                }
            }.pickerStyle(.segmented)
            Text(format == .wav ? "WAV は大きくなります(1時間で約300MB)。" : format == .mp3 ? "MP3 は1時間で約20MBです。" : "M4A(AAC)は1時間で約30〜60MBです。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("やめる", role: .cancel) { shown = false }
                Button("書き出す…") { save() }.buttonStyle(.borderedProminent)
                    .disabled(!whole && from >= to)
            }
        }
        .padding(20).frame(width: 460)
        .onAppear { from = day.start; to = day.end }
    }

    private func save() {
        let panel = NSSavePanel()
        let stamp = (whole ? day.start : from).formatted(.iso8601.year().month().day()) + "_"
            + (whole ? day.start : from).formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)).replacingOccurrences(of: ":", with: "")
            + "-" + (whole ? day.end : to).formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)).replacingOccurrences(of: ":", with: "")
        panel.nameFieldStringValue = "PersonalMemory_\(stamp).\(format.fileExtension)"
        panel.allowedContentTypes = [UTType(filenameExtension: format.fileExtension) ?? .audio]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        audio.export(from: whole ? day.start : from, to: whole ? day.end : to, format: format, destination: url)
        shown = false
    }
}
