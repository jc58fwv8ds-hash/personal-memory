import Foundation
import CalendarDomain

/// Calendar and memo suggestions for the selected day: the local model proposes them from the day's text,
/// and the user confirms each one before it is saved. Split out of DaySession.swift (2026-12-15) so each
/// file stays within the size the boundary check allows; the code is unchanged.
extension DaySession {
    /// The local model sorts the day's transcript into calendar events and memos, an hour or so at a time.
    func suggest(model: String) {
        guard let day else { return }
        // The readable record has fewer mishearings: suggest from it when the day has one (2026-10-28).
        let batches = LocalItemService.batches(of: cleanText.isEmpty ? transcriptText : cleanText)
        guard !batches.isEmpty else { message = "文字起こしされた言葉がありません。先に文字起こししてください。"; return }
        run { [self] in
            var added = 0, skipped = 0, failed = 0
            for (index, batch) in batches.enumerated() {
                try Task.checkCancellation()
                progress = (index, batches.count)
                message = "ローカルAIが項目に分けています(\(index + 1)/\(batches.count))。このMacの外には送りません。"
                do {
                    let decoded = try await LocalItemService().suggestions(in: batch, day: day.day,
                        timeZoneID: TimeZone.current.identifier, model: model)
                    let before = suggestions.count
                    suggestions = try suggestionBook.merge(decoded.items, day: day.day)
                    added += suggestions.count - before; skipped += decoded.skipped
                } catch is CancellationError { throw CancellationError() }
                catch { failed += 1 }
            }
            message = "\(added)件の候補を足しました。" + (skipped > 0 ? "原文と合わない\(skipped)件は除きました。" : "")
                + (failed > 0 ? "\(failed)回分はAIの答えを使えませんでした。もう一度押せます。" : "")
                + "不要にしたものと保存したものは、やり直しても戻りません。"
        }
    }

    func edit(_ item: ItemSuggestion) {
        guard !busy, let saved = suggestions.first(where: { $0.id == item.id }), saved.state == .suggested else { return }
        persist(item)
    }

    func dismiss(_ id: UUID) {
        guard var item = suggestions.first(where: { $0.id == id }), item.state == .suggested else { return }
        item.state = .dismissed
        persist(item)
    }

    func restore(_ id: UUID) {
        guard var item = suggestions.first(where: { $0.id == id }), item.state == .dismissed else { return }
        item.state = .suggested
        persist(item)
    }

    /// Saves one confirmed suggestion to Calendar or Notes. `.saving` is written first: if the app stops in between,
    /// the item is left for the user to check instead of being saved twice.
    func save(_ id: UUID) {
        guard let day, let item = suggestions.first(where: { $0.id == id }), item.state == .suggested else { return }
        run { [self] in
            let quote = "録音(\(day.day.formatted(date: .abbreviated, time: .omitted)))より:「\(item.sourceQuote)」"
            if item.kind == .calendar {
                guard let start = item.start, let end = item.end, end > start else {
                    throw CalendarFlowError.message("開始と終了の日時を入れてから保存してください。")
                }
                try await calendarWriter.authorize()
                try mark(item, .saving)
                do {
                    _ = try calendarWriter.save(CalendarProposal(title: item.title, sourceQuote: item.sourceQuote, start: start, end: end,
                        notes: [item.body, quote].filter { !$0.isEmpty }.joined(separator: "\n\n"), dateConfirmed: true),
                        timeZoneID: TimeZone.current.identifier)
                } catch { try mark(item, .suggested); throw error }
                try mark(item, .saved)
                message = "「\(item.title)」をカレンダーに保存しました。"
            } else {
                try mark(item, .saving)
                do { _ = try notes.save(title: item.title, body: [item.body, quote].filter { !$0.isEmpty }.joined(separator: "\n\n")) }
                catch { try mark(item, .suggested); throw error }
                try mark(item, .saved)
                message = "「\(item.title)」をメモに保存しました。"
            }
        }
    }

    func mark(_ item: ItemSuggestion, _ state: ItemSuggestion.State) throws {
        guard let day else { return }
        var changed = item
        changed.state = state
        suggestions = try suggestionBook.update(changed, day: day.day)
    }

    func persist(_ item: ItemSuggestion) {
        guard let day else { return }
        do { suggestions = try suggestionBook.update(item, day: day.day) }
        catch { message = "変更を保存できませんでした。\(error.localizedDescription)" }
    }
}
