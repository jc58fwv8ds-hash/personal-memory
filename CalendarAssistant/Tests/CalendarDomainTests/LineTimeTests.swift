// Local Factory 課題 pm-day-12 の見える試験と隠し試験(HarnessTasks/pm-day-12)。
import Foundation
import Testing
@testable import CalendarDomain
fileprivate func tokyoCalendar() -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
// 2027-01-15 10:00 in Tokyo.
fileprivate let someMorning = Date(timeIntervalSince1970: 1_799_974_800)

@Test fileprivate func theLinesTimeIsThatMinuteOnTheDay() {
    let clock = LineTime.clock(of: "[11:26] 話者1: 養生テープは逆に", day: someMorning, calendar: tokyoCalendar())
    // 2027-01-15 11:26 in Tokyo = 02:26 UTC.
    #expect(clock == Date(timeIntervalSince1970: 1_799_974_800 + 3600 + 26 * 60))
}

@Test fileprivate func aLineWithoutATimeHasNone() {
    #expect(LineTime.clock(of: "(清書なし・書き起こしのまま)", day: someMorning, calendar: tokyoCalendar()) == nil)
}

@Test fileprivate func holdoutMidnightAndTheLastMinute() {
    let c = tokyoCalendar(), start = c.startOfDay(for: someMorning)
    #expect(LineTime.clock(of: "[00:00] あ", day: someMorning, calendar: c) == start)
    #expect(LineTime.clock(of: "[23:59] あ", day: someMorning, calendar: c) == start.addingTimeInterval(86_340))
}

@Test fileprivate func holdoutOutOfRangeAndMalformedTimesHaveNone() {
    let c = tokyoCalendar()
    for line in ["[24:00] あ", "[12:60] あ", "[9:05] あ", "[1a:05] あ", "11:26 あ", "[11:26", "", " [11:26] あ", "[１１:２６] あ"] {
        #expect(LineTime.clock(of: line, day: someMorning, calendar: c) == nil, "\(line)")
    }
}

@Test fileprivate func holdoutTheDayIsReadInTheCalendarsZone() {
    var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
    // 2027-01-15 01:00 UTC is still the 15th in UTC; 10:00 there is 10:00 UTC.
    #expect(LineTime.clock(of: "[10:00] あ", day: someMorning, calendar: utc) == Date(timeIntervalSince1970: 1_799_974_800 - 3600 + 10 * 3600))
}
