import SwiftUI
import CalendarDomain

/// One calendar or memo suggestion: edit, then save or dismiss (2026-10-26).
struct SuggestionCard: View {
    let item: ItemSuggestion
    let update: (ItemSuggestion) -> Void
    let save: () -> Void
    let dismiss: () -> Void

    private func field(_ path: WritableKeyPath<ItemSuggestion, String>) -> Binding<String> {
        Binding(get: { item[keyPath: path] }, set: { var edited = item; edited[keyPath: path] = $0; update(edited) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("保存先", selection: Binding(get: { item.kind }, set: { kind in
                    var edited = item; edited.kind = kind
                    if kind == .memo { edited.start = nil; edited.end = nil }
                    update(edited)
                })) {
                    Label("カレンダー", systemImage: "calendar").tag(ItemSuggestion.Kind.calendar)
                    Label("メモ", systemImage: "note.text").tag(ItemSuggestion.Kind.memo)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 220)
                Spacer()
                switch item.state {
                case .saved: Label("保存済み", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .saving: Label("保存できたか確かめてください(二重保存を防ぐため止めています)", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange).font(.caption)
                default: EmptyView()
                }
            }
            TextField("件名", text: field(\.title)).font(.title3.weight(.semibold))
            TextField("内容", text: field(\.body), axis: .vertical).lineLimit(1...4)
            Label(item.sourceQuote, systemImage: "quote.bubble").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            if item.kind == .calendar {
                if let start = item.start, let end = item.end {
                    HStack {
                        DatePicker("開始", selection: Binding(get: { start }, set: { var e = item; e.start = $0; update(e) }))
                        DatePicker("終了", selection: Binding(get: { end }, set: { var e = item; e.end = $0; update(e) }))
                    }
                } else {
                    HStack {
                        Label("録音では日時がはっきりしませんでした。", systemImage: "questionmark.circle").foregroundStyle(.orange)
                        Button("日時を入れる") {
                            var edited = item
                            let next = Calendar.current.nextDate(after: Date(), matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? Date()
                            edited.start = next; edited.end = next.addingTimeInterval(3600); update(edited)
                        }
                    }
                }
            }
            if item.state == .suggested {
                HStack {
                    Button("不要", action: dismiss)
                    Spacer()
                    Button(item.kind == .calendar ? "カレンダーに保存…" : "メモに保存…", action: save)
                        .buttonStyle(.borderedProminent)
                        .disabled(item.title.trimmingCharacters(in: .whitespaces).isEmpty
                                  || (item.kind == .calendar && (item.start == nil || item.end == nil || item.end! <= item.start!)))
                }
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.quaternary))
        .disabled(item.state != .suggested)
    }
}
