import SwiftUI
import CalendarDomain
import SessionDomain

/// Correct one 10-minute piece of the day's transcript by hand (2026-11-01). Suggestions and the readable record are
/// made from this text, so a misheard name or number can be fixed before they are made again.
struct TranscriptEditSheet: View {
    @Bindable var session: DaySession
    let day: RecordingDay<SessionChunkReceipt>
    @Binding var shown: Bool
    @State private var pieceID: UUID?
    @State private var text = ""

    private var transcribed: [SessionChunkReceipt] {
        day.pieces.filter { session.transcript.pieces[$0.chunkID.uuidString] != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("書き起こしを直す").font(.headline)
            Picker("区切り", selection: $pieceID) {
                ForEach(transcribed) { piece in
                    let edited = session.transcript.pieces[piece.chunkID.uuidString]?.edited == true
                    Text(piece.start.formatted(date: .omitted, time: .shortened) + "〜" + piece.end.formatted(date: .omitted, time: .shortened)
                         + (edited ? "(直した)" : "")).tag(Optional(piece.chunkID))
                }
            }
            if !session.audioDeleted(day) {
                // 2026-11-01: a sheet blocks the day's player behind it, so the same player is here too.
                DayAudioBar(audio: session.audio, day: day, compact: true)
            }
            TextEditor(text: $text).font(.body).frame(minHeight: 320)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            Text("「[時刻] 話者N:」の形は残してください。直した区切りは「書き起こしをやり直す」で上書きされません。")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("やめる", role: .cancel) { shown = false }
                Button("保存する") {
                    if let piece = transcribed.first(where: { $0.chunkID == pieceID }) { session.saveEdit(piece, text: text) }
                    shown = false
                }.buttonStyle(.borderedProminent).disabled(pieceID == nil)
            }
        }
        .padding(20).frame(width: 640)
        .onAppear { pieceID = transcribed.first?.chunkID }
        .onChange(of: pieceID) { _, id in
            text = id.flatMap { session.transcript.pieces[$0.uuidString]?.text } ?? ""
            if let id { session.audio.seek(toPiece: id) }
        }
    }
}
