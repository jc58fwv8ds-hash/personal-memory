import Foundation

/// Kanji numerals as digits, only for comparing numbers (2026-10-28). The readable record writes 3800 where the
/// transcript said 三千八百, and that was marked as a number nobody heard. Research passed on by the user: keep such
/// deterministic conversions in tested code, not in the model. Text shown to people is not converted.
public enum KanjiNumerals {
    private static let digitMap: [Character: Int] = ["〇": 0, "零": 0, "一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
    private static let unitMap: [Character: Int] = ["十": 10, "百": 100, "千": 1000, "万": 10000]

    public static func normalize(_ text: String) -> String {
        let chars = Array(text)
        var result = ""
        var i = 0
        while i < chars.count {
            if digitMap[chars[i]] != nil || unitMap[chars[i]] != nil {
                var j = i
                while j < chars.count, (digitMap[chars[j]] != nil || unitMap[chars[j]] != nil) { j += 1 }
                let run = chars[i..<j]
                // Without 十百千万, one digit per character: keeps leading zeros (〇九〇 is 090) and cannot overflow.
                result += run.contains { unitMap[$0] != nil } ? String(convert(run)) : run.map { String(digitMap[$0]!) }.joined()
                i = j
            } else {
                result.append(chars[i])
                i += 1
            }
        }
        return result
    }

    private static func convert(_ slice: ArraySlice<Character>) -> Int {
        let hasUnit = slice.contains { unitMap[$0] != nil }
        if !hasUnit {
            return slice.map { digitMap[$0]! }.reduce(0) { $0 * 10 + $1 }
        }
        var total = 0
        var section = 0
        var current = 0
        var sawUnit = false
        var sawDigit = false
        for ch in slice {
            if let d = digitMap[ch] {
                if sawUnit {
                    current = d
                    sawUnit = false
                } else {
                    current = current == 0 ? d : current * 10 + d
                }
                sawDigit = true
            } else if let u = unitMap[ch] {
                if u == 10000 {
                    let s = section + (sawDigit ? current : 1)
                    total += s * 10000
                    section = 0
                    current = 0
                    sawDigit = false
                } else {
                    section += (current == 0 ? 1 : current) * u
                    current = 0
                }
                sawUnit = true
            }
        }
        return total + section + current
    }
}
