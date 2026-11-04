import Foundation

/// A long piece's transcripts cut into parts the local model can write back in one answer (2026-11-01). On 10/27 the
/// six longest pieces (2000-3000 characters) came back cut off at the answer's limit and could not be read.
public enum CleanBatches {
    public struct Batch: Equatable, Sendable {
        public let primary: String
        public let second: String
        public init(primary: String, second: String) { self.primary = primary; self.second = second }
    }

    private struct Item {
        let minute: String?
        let lines: [String]
    }

    private static func parse(_ text: String) -> [Item] {
        var items: [Item] = []
        for line in text.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if line.hasPrefix("[") {
                let body = line.dropFirst()
                if body.count >= 6, body[body.index(body.startIndex, offsetBy: 5)] == "]" {
                    let minute = String(body[body.startIndex..<body.index(body.startIndex, offsetBy: 5)])
                    if minute.count == 5, minute[minute.index(minute.startIndex, offsetBy: 2)] == ":",
                       minute.prefix(2).allSatisfy(\.isNumber), minute.suffix(2).allSatisfy(\.isNumber) {
                        items.append(Item(minute: minute, lines: [line]))
                        continue
                    }
                }
            }
            if let last = items.last {
                items[items.count - 1] = Item(minute: last.minute, lines: last.lines + [line])
            } else {
                items.append(Item(minute: nil, lines: [line]))
            }
        }
        return items
    }

    /// Splits `primary` (the transcript) and `second` (the second opinion), both "[HH:mm] text" lines, at minute changes.
    public static func split(primary: String, second: String, maxCharacters: Int) -> [Batch] {
        let primaryItems = parse(primary)
        let secondItems = parse(second)
        var batches: [[Item]] = []
        for item in primaryItems {
            if let last = batches.last, !last.isEmpty {
                let lastMinute = last.last?.minute
                let lastLength = last.flatMap(\.lines).joined(separator: "\n").count
                let itemLength = item.lines.joined(separator: "\n").count
                if lastMinute != item.minute && lastLength + 1 + itemLength > maxCharacters {
                    batches.append([item])
                } else {
                    batches[batches.count - 1].append(item)
                }
            } else {
                batches.append([item])
            }
        }
        if batches.count <= 1 {
            return [Batch(primary: primary, second: second)]
        }
        var secondLines: [[String]] = batches.map { _ in [] }
        for item in secondItems {
            var target = 0
            if let minute = item.minute {
                for (index, batch) in batches.enumerated() {
                    if let start = batch.first?.minute, start <= minute {
                        target = index
                    }
                }
            }
            secondLines[target].append(contentsOf: item.lines)
        }
        return zip(batches, secondLines).map { batch, lines in
            Batch(primary: batch.flatMap(\.lines).joined(separator: "\n"), second: lines.joined(separator: "\n"))
        }
    }
}
