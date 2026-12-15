import Foundation
import CalendarDomain
import SessionDomain

/// The iPhone as the second microphone in the day's text (2026-11-23, MicChoice): for each 30 s of a Watch piece, the
/// device that heard more. The iPhone's speakers are numbered by its own detector, so its lines carry no speaker.
extension DaySession {
    /// The Watch piece's transcription with the stretches the iPhone heard better, or nil when the iPhone did not record
    /// that time. Each iPhone piece is transcribed once (PhoneRecordings keeps it); the Watch's own phrases stay in
    /// `watchPhrases` whenever a stretch came from the iPhone.
    func phoneMerged(_ watch: PieceTranscription, piece: SessionChunkReceipt) async throws -> PieceTranscription? {
        let phone = PhoneRecordings.shared
        let overlapping = phone.overlapping(piece.start, piece.end)
        guard !overlapping.isEmpty else { return nil }
        let own = watch.watchPhrases ?? watch.phrases ?? []
        var second: [PieceTranscription.Phrase] = []
        for receipt in overlapping {
            try Task.checkCancellation()
            let heard = try await phoneHeard(receipt)
            let offset = receipt.start.timeIntervalSince(piece.start)
            second += (heard.phrases ?? []).map { phrase in
                var moved = phrase
                moved.start += offset; moved.end += offset; moved.speaker = nil
                return moved
            }
        }
        let choice = MicChoice.choose(first: own, second: second, length: piece.end.timeIntervalSince(piece.start),
                                      start: \.start, characters: { TranscriptCoverage.characters(in: $0.text) })
        var result = watch
        result.phrases = choice.phrases
        result.watchPhrases = choice.chosen > 0 ? own : nil
        result.phoneStretches = choice.chosen
        result.heardStretches = choice.heard
        result.text = TranscriptAssembler.lines(choice.phrases.map {
            TranscriptAssembler.Phrase(start: $0.start, end: $0.end, text: $0.text, speaker: $0.speaker, alternative: $0.alternative)
        }, pieceStart: piece.start, timeZone: .current)
        result.characters = TranscriptCoverage.characters(in: result.text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasPrefix(TranscriptAssembler.alternativeMark) }.joined(separator: "\n"))
        if case .suspect = TranscriptCoverage.assess(speechSeconds: result.speechSeconds, characters: result.characters) {
            result.suspect = true
        } else { result.suspect = false }
        result.status = result.speechSeconds == 0 && result.characters == 0 ? .noSpeech
            : (result.suspect || (result.speechSeconds > 0 && result.characters == 0) ? .needsReview : .success)
        return result
    }

    /// The iPhone piece as its recognizer heard it, transcribed once and kept (PhoneRecordings).
    func phoneHeard(_ receipt: SessionChunkReceipt) async throws -> PieceTranscription {
        let phone = PhoneRecordings.shared
        if let saved = phone.saved(receipt.chunkID), saved.method == Self.bestMethod { return saved }
        var fresh = try await transcriber.transcribe(phone.audioURL(for: receipt), start: receipt.start)
        fresh.text = ""
        try phone.save(fresh, receipt.chunkID)
        return fresh
    }

    /// The times only the iPhone recorded (2026-11-25, the user: iPhone だけが録れている区間は文字起こしして正しい位置に
    /// 差し込み): each iPhone piece of the day keeps, under its own ID in the day's transcript, the phrases that fall in no
    /// Watch piece (MicChoice.uncovered), so the day's text puts them at their time. A piece corrected by hand is kept.
    /// Returns the characters written.
    @discardableResult
    func phoneOnly(_ day: RecordingDay<SessionChunkReceipt>) async throws -> Int {
        let phone = PhoneRecordings.shared
        let watch = receiver.savedChunks.map { (start: $0.start, end: $0.end) }
        let pieces = phone.receipts.filter { Calendar.current.startOfDay(for: $0.start) == day.day && !phone.workspace.isRetired($0.chunkID) }
        let redoable = Set(try transcriptBook.redoable(pieces.map(\.chunkID), day: day.day))
        var written = 0
        for receipt in pieces where redoable.contains(receipt.chunkID) {
            try Task.checkCancellation()
            // A piece that lies wholly inside the Watch's pieces has nothing of its own.
            let inside = watch.contains { $0.start <= receipt.start && receipt.end <= $0.end }
                || (try? transcriptBook.load(day: day.day).pieces[receipt.chunkID.uuidString]) == nil
                && watch.filter { min($0.end, receipt.end) > max($0.start, receipt.start) }
                    .reduce(0) { $0 + min($1.end, receipt.end).timeIntervalSince(max($1.start, receipt.start)) }
                    >= receipt.end.timeIntervalSince(receipt.start) - 1
            if inside { continue }
            var heard = try await phoneHeard(receipt)
            let own = MicChoice.uncovered(heard.phrases ?? [], pieceStart: receipt.start, firstPieces: watch, start: \.start)
            heard.phrases = own.map { var phrase = $0; phrase.speaker = nil; return phrase }
            heard.text = TranscriptAssembler.lines(own.map {
                TranscriptAssembler.Phrase(start: $0.start, end: $0.end, text: $0.text, speaker: nil, alternative: $0.alternative)
            }, pieceStart: receipt.start, timeZone: .current)
            heard.characters = TranscriptCoverage.characters(in: heard.text.split(separator: "\n", omittingEmptySubsequences: false)
                .filter { !$0.hasPrefix(TranscriptAssembler.alternativeMark) }.joined(separator: "\n"))
            heard.method += "+iPhoneのみ"
            // Placed in the day by its first phrase's moment, not the iPhone piece's start: the piece may begin inside a Watch piece.
            let first = own.map(\.start).min().map { receipt.start.addingTimeInterval($0) } ?? receipt.start
            let saved = try transcriptBook.record(heard.text, piece: receipt.chunkID, start: first, day: day.day)
            var dayCoverage = loadCoverage(day.day)
            var kept = heard; kept.text = ""
            dayCoverage[receipt.chunkID.uuidString] = kept
            try saveCoverage(dayCoverage, day.day)
            if selected == day.day { transcript = saved; coverage = dayCoverage }
            written += heard.characters
        }
        return written
    }

    /// Every day the iPhone recorded, its pieces' text rebuilt with the iPhone's better stretches. The Watch side is not
    /// heard again: its phrases are in the day's coverage. Pieces corrected by hand are kept as they are.
    func mergePhoneAllDays() {
        let phone = PhoneRecordings.shared
        let all = days.filter { day in !audioDeleted(day) && phone.receipts.contains { Calendar.current.startOfDay(for: $0.start) == day.day } }
        run { [self] in
            log("iPhone の録音を合わせます: \(all.count) 日、iPhone の録音 \(phone.receipts.count) 件")
            var chosen = 0, heard = 0
            for (index, day) in all.enumerated() {
                let redoable = Set(try transcriptBook.redoable(day.pieces.map(\.chunkID), day: day.day))
                var dayCoverage = loadCoverage(day.day)
                var dayChosen = 0, dayHeard = 0
                for (number, piece) in day.pieces.enumerated() where redoable.contains(piece.chunkID) {
                    try Task.checkCancellation()
                    progress = (number, day.pieces.count)
                    message = "iPhone の録音と合わせています(\(index + 1)/\(all.count) 日目、\(number + 1)/\(day.pieces.count))。"
                    guard let watch = dayCoverage[piece.chunkID.uuidString], watch.method == Self.bestMethod,
                          let merged = try await phoneMerged(watch, piece: piece) else { continue }
                    let saved = try transcriptBook.record(merged.text, piece: piece.chunkID, start: piece.start, day: day.day)
                    var kept = merged; kept.text = ""
                    dayCoverage[piece.chunkID.uuidString] = kept
                    try saveCoverage(dayCoverage, day.day)
                    if selected == day.day { transcript = saved; coverage = dayCoverage }
                    dayChosen += merged.phoneStretches ?? 0; dayHeard += merged.heardStretches ?? 0
                }
                chosen += dayChosen; heard += dayHeard
                let alone = try await phoneOnly(day)
                if alone > 0 { log("  iPhone だけが録れていた時間から \(alone) 字を差し込みました") }
                log("\(index + 1)/\(all.count) \(day.day.formatted(date: .numeric, time: .omitted)): 声のあった \(dayHeard) 区間のうち \(dayChosen) 区間を iPhone から")
            }
            refreshCounts()
            message = "iPhone の録音と合わせました(\(all.count) 日、声のあった \(heard) 区間のうち \(chosen) 区間で iPhone のほうがよく聞こえていました)。"
            log(message)
        }
    }
}
