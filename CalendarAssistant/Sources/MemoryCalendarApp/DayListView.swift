import SwiftUI
import CalendarDomain
import SessionDomain

/// The days the Watch recorded, one button each; the chosen day is transcribed, sorted and saved as a whole (2026-10-26).
struct DayListView: View {
    @Bindable var session: DaySession
    @ObservedObject var receiver: NearbyChunkReceiver
    let model: String
    @State private var query = ""
    @State private var hits: [TranscriptSearch.Hit] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                TextField("過去の発話を検索(語句・話者2 のように話者も指定できます)", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { hits = session.search(query) }
                Button("検索", systemImage: "magnifyingglass") { hits = session.search(query) }
                    .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !hits.isEmpty {
                Text("検索結果 \(hits.count)件(新しい順)").font(.headline)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(hits.enumerated()), id: \.offset) { _, hit in
                            Button {
                                session.select(hit.day)
                            } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(hit.day, format: .dateTime.month().day().weekday()).monospacedDigit()
                                    Text(hit.source.rawValue).font(.caption).foregroundStyle(.secondary)
                                    Text(hit.line).lineLimit(2).multilineTextAlignment(.leading)
                                }
                            }.buttonStyle(.plain)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 160).padding(8).overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            }
            if session.days.isEmpty {
                ContentUnavailableView("まだ録音が届いていません", systemImage: "applewatch",
                    description: Text("Watchで録音すると、iPhoneを通してこのMacに届き、日ごとにまとまります。下の「iPhoneとの接続」を確かめてください。"))
            } else {
                Text("録音した日").font(.headline)
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(session.days, id: \.day) { day in
                            DayButton(day: day, transcribed: session.transcribedByDay[day.day] ?? 0,
                                      audioDeleted: session.audioDeleted(day), selected: session.selected == day.day) {
                                session.select(day.day)
                            }
                        }
                    }.padding(.vertical, 2)
                }.disabled(session.busy)
            }
            if let day = session.day {
                DayDetail(session: session, day: day, model: model)
            }
        }
        .onAppear {
            session.refreshCounts()
            session.shareEarlierDeletions()
            if session.selected == nil, let newest = session.days.first { session.select(newest.day) }
        }
        .onChange(of: receiver.savedChunks.count) { _, _ in session.refreshCounts() }
    }
}

private struct DayButton: View {
    let day: RecordingDay<SessionChunkReceipt>
    let transcribed: Int
    let audioDeleted: Bool
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(day.day, format: .dateTime.month().day().weekday()).font(.headline)
                Text(span).font(.caption).monospacedDigit().lineLimit(1)
                Text(length).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Label(status, systemImage: transcribed >= day.pieces.count ? "checkmark.circle.fill" : "waveform")
                    .font(.caption).foregroundStyle(transcribed >= day.pieces.count ? .green : .secondary)
            }
            .frame(width: 160, alignment: .leading).padding(12)
            .background(selected ? Color.teal.opacity(0.18) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Color.teal : .clear, lineWidth: 2))
        }.buttonStyle(.plain)
    }

    private var span: String {
        day.start.formatted(date: .omitted, time: .shortened) + "〜" + day.end.formatted(date: .omitted, time: .shortened)
    }

    private var length: String {
        let minutes = Int(day.seconds / 60)
        return "録音 " + (minutes >= 60 ? "\(minutes / 60)時間\(minutes % 60)分" : "\(minutes)分")
    }

    private var status: String {
        if transcribed >= day.pieces.count { return audioDeleted ? "文字起こし済み・音声削除" : "文字起こし済み" }
        return transcribed == 0 ? "未文字起こし" : "文字起こし \(transcribed * 100 / max(day.pieces.count, 1))%"
    }
}

private struct DayDetail: View {
    @Bindable var session: DaySession
    let day: RecordingDay<SessionChunkReceipt>
    var receiver: NearbyChunkReceiver { session.receiver }
    let model: String
    @State private var showDismissed = false
    @State private var editing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(day.day, format: .dateTime.year().month().day().weekday()).font(.title2.weight(.medium))
            if !session.audioDeleted(day) {
                DayAudioBar(audio: session.audio, day: day)
            }
            HStack(spacing: 10) {
                Button("この日を文字起こし", systemImage: "text.word.spacing") { session.transcribeDay() }
                    .buttonStyle(.borderedProminent)
                    .disabled(session.busy || session.audioDeleted(day))
                Button("項目に分けて提案", systemImage: "sparkles") { session.suggest(model: model) }
                    .buttonStyle(.borderedProminent)
                    .disabled(session.busy || session.transcriptText.isEmpty)
                if session.busy {
                    ProgressView().controlSize(.small)
                    Button("止める") { session.cancel() }
                }
            }
            ForEach(session.auditNotes, id: \.self) { note in
                Label(note, systemImage: "waveform.badge.exclamationmark").foregroundStyle(.red).font(.callout)
            }
            ForEach(session.routeNotes, id: \.self) { note in
                Label(note, systemImage: "arrow.triangle.2.circlepath").foregroundStyle(.orange).font(.callout)
            }
            if session.legacyPieces > 0 || !session.suspectPieces.isEmpty {
                HStack(alignment: .top) {
                    Label((session.legacyPieces > 0 ? "より正確な方式で書き起こし直せる区切りが\(session.legacyPieces)件あります(このMacで最も正確な方式: \(DaySession.bestMethod)、話者の区別つき)。" : "")
                          + (session.suspectPieces.isEmpty ? "" : "話していた時間のわりに文字が少ない区切り: " + session.suspectPieces.map { $0.start.formatted(date: .omitted, time: .shortened) }.joined(separator: "、")),
                          systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                    Spacer()
                    Button("書き起こしをやり直す…") { session.confirmingRetranscribe = true }.disabled(session.busy || session.audioDeleted(day))
                }
            }
            if let progress = session.progress {
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
            }
            Text(session.message).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                .padding().background(.teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            if !session.transcriptText.isEmpty {
                // 2026-10-28: the readable record next to the transcript; the transcript is always kept.
                HStack {
                    Picker("表示", selection: $session.showClean) {
                        Text("清書").tag(true)
                        Text("元の書き起こし").tag(false)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 240)
                    Spacer()
                    Button("書き起こしを直す…", systemImage: "pencil") { editing = true }.disabled(session.busy)
                    if session.piecesWithoutClean > 0 {
                        Button("清書を作る(\(session.piecesWithoutClean)区切り)", systemImage: "text.badge.checkmark") { session.makeClean(model: model) }
                            .disabled(session.busy)
                    }
                }
                TextField("この日の場面(例: 職場の会議、自分は準備の担当)。清書のAIに伝えます", text: Binding(
                    get: { session.sceneNote }, set: { session.sceneNote = $0 }))
                    .textFieldStyle(.roundedBorder).font(.callout)
                let shown = session.showClean ? session.cleanText : session.transcriptText
                ScrollView {
                    if shown.isEmpty {
                        Text("まだ清書がありません。「清書を作る」を押すと、ローカルAIが10分ごとに読める文に整えます(1区切り1〜2分)。")
                            .frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(.secondary)
                    } else {
                        // 2026-11-01: the time at the head of a line plays the day from that minute.
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(shown.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                                if !session.audioDeleted(day), let clock = LineTime.clock(of: line, day: day.day, calendar: .current) {
                                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                                        Button(String(line.prefix(7))) { session.audio.play(from: clock) }
                                            .buttonStyle(.link).monospacedDigit().help("この時刻から再生")
                                        Text(String(line.dropFirst(8))).textSelection(.enabled)
                                    }
                                } else if line.hasPrefix(TranscriptAssembler.alternativeMark) {
                                    // Another recognizer's hearing (AltHearing): set apart so it is not read as the transcript.
                                    Text(line).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                                        .help("別のモデルの聞き取り。行の時刻を押して聞いて確かめられます")
                                } else {
                                    Text(line).textSelection(.enabled)
                                }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.frame(height: 320).padding(8).overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            }
            let open = session.suggestions.filter { $0.state != .dismissed }
            if !open.isEmpty { Text("保存の候補").font(.headline) }
            ForEach(open) { item in
                SuggestionCard(item: item, update: { session.edit($0) }, save: { session.pendingSave = item.id },
                               dismiss: { session.dismiss(item.id) })
                    .disabled(session.busy)
            }
            let dismissed = session.suggestions.filter { $0.state == .dismissed }
            if !dismissed.isEmpty {
                DisclosureGroup("不要にした候補(\(dismissed.count)件)", isExpanded: $showDismissed) {
                    ForEach(dismissed) { item in
                        HStack {
                            Text(item.title).foregroundStyle(.secondary)
                            Spacer()
                            Button("戻す") { session.restore(item.id) }
                        }
                    }
                }
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("この日の音声").font(.headline)
                    Text(session.audioDeleted(day) ? "このMacからは削除済みです(文字起こしと候補は残っています)。"
                         : DaySession.hasSharedFolder ? "文字起こしの後は、この日の音声をMac・共有フォルダ・iPhoneから削除できます。"
                         : "文字起こしの後は、この日の音声をこのMacから削除できます(共有フォルダが無いため、iPhoneのコピーは残ります)。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("この日の音声を削除…", systemImage: "trash", role: .destructive) { session.confirmingDelete = true }
                    .disabled(session.busy || session.audioDeleted(day))
            }
        }
        .sheet(isPresented: $editing) { TranscriptEditSheet(session: session, day: day, shown: $editing) }
        .task(id: day.day) {
            await session.audio.load(day: day.day, pieces: day.pieces.map { ($0.chunkID, $0.start, receiver.audioURL(for: $0)) })
        }
        .alert(saveTitle, isPresented: Binding(get: { session.pendingSave != nil }, set: { if !$0 { session.pendingSave = nil } }),
               presenting: session.pendingSave) { id in
            Button("保存する") { session.save(id); session.pendingSave = nil }
            Button("戻る", role: .cancel) { session.pendingSave = nil }
        } message: { id in
            Text(saveSummary(id))
        }
        .alert("この日の書き起こしをやり直しますか?", isPresented: $session.confirmingRetranscribe) {
            Button("やり直す") { session.transcribeDay(again: true) }
            Button("やめる", role: .cancel) {}
        } message: {
            Text("音声が残っている区切りを、このMacで最も正確な方式ですべて書き起こし直し、今の書き起こしを置き換えます。処理はすべてこのMacの中です。候補と清書は残ります(清書は「清書を作る」で作り直せます)。")
        }
        .alert("この日の音声を削除しますか?", isPresented: $session.confirmingDelete) {
            Button("ゴミ箱に移す", role: .destructive) { session.deleteAudio() }
            Button("やめる", role: .cancel) {}
        } message: {
            Text(DeletionNotice.confirmation(day: day.day.formatted(date: .abbreviated, time: .omitted),
                                             untranscribed: day.pieces.count - (session.transcribedByDay[day.day] ?? 0),
                                             sharedFolder: DaySession.hasSharedFolder))
        }
    }

    private var saveTitle: String {
        session.suggestions.first { $0.id == session.pendingSave }?.kind == .calendar ? "カレンダーに保存しますか?" : "メモに保存しますか?"
    }

    private func saveSummary(_ id: UUID) -> String {
        guard let item = session.suggestions.first(where: { $0.id == id }) else { return "" }
        if item.kind == .calendar, let start = item.start, let end = item.end {
            return "\(item.title)\n\(start.formatted(date: .abbreviated, time: .shortened)) 〜 \(end.formatted(date: .omitted, time: .shortened))\n\nmacOSの設定に従うカレンダーに追加します。既存の予定は読み取りません。"
        }
        return "\(item.title)\n\n「メモ」アプリに新しいメモを1つ作ります。既存のメモは読み取らず、変更もしません。初回はmacOSが操作の許可を確認します。"
    }
}
