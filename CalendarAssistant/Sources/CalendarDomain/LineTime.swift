import Foundation

/// The clock time a line of the day's text starts with (2026-11-01): transcripts and readable records write each line
/// as "[HH:mm] text", and pressing that time plays the day from the start of that minute.
public enum LineTime {
    /// The start of the minute "[HH:mm]" at the head of `line` on the day of `day`, in `calendar`'s time zone; nil when
    /// the line does not start with "[", two digits, ":", two digits and "]", or the hour is not 0-23 or the minute 0-59.
    public static func clock(of line: String, day: Date, calendar: Calendar) -> Date? {
        guard line.hasPrefix("["), line.count >= 7, line[line.index(line.startIndex, offsetBy: 3)] == ":",
              line[line.index(line.startIndex, offsetBy: 6)] == "]" else { return nil }
        let hour = line[line.index(line.startIndex, offsetBy: 1)...line.index(line.startIndex, offsetBy: 2)]
        let minute = line[line.index(line.startIndex, offsetBy: 4)...line.index(line.startIndex, offsetBy: 5)]
        guard hour.allSatisfy({ $0.isASCII && $0.isNumber }), minute.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        guard let h = Int(hour), let m = Int(minute), h <= 23, m <= 59 else { return nil }
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month, .day], from: day)) else { return nil }
        return calendar.date(byAdding: DateComponents(hour: h, minute: m), to: start)
    }
}
