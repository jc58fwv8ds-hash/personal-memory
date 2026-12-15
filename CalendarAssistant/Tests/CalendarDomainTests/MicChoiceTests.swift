import Foundation
import Testing
@testable import CalendarDomain

struct MicChoiceTests {
    typealias P = (start: Double, text: String)
    func choose(_ first: [P], _ second: [P], length: Double = 600) -> MicChoice.Result<P> {
        MicChoice.choose(first: first, second: second, length: length, start: { $0.start }, characters: { $0.text.count })
    }

    @Test func aStretchTheWatchMissedComesFromTheIPhone() {
        let result = choose([(5, "おはようございます"), (35, "")], [(4, "おはようございます"), (36, "会議室はこちらの方でセッティングしてもらって大丈夫です")])
        #expect(result.phrases.map(\.text) == ["おはようございます", "会議室はこちらの方でセッティングしてもらって大丈夫です"])
        #expect(result.chosen == 1)
        #expect(result.heard == 2)
    }

    @Test func nearlyEqualStretchesStayWithTheWatch() {
        let result = choose([(10, "在庫は三千八百本ぐらい")], [(11, "在庫は三千八百本ぐらいです")])
        #expect(result.phrases.map(\.text) == ["在庫は三千八百本ぐらい"])
        #expect(result.chosen == 0)
    }

    @Test func phrasesOfAnotherPieceAreLeftOut() {
        let result = choose([], [(-20, "前の区切りの話"), (100, "この区切りの話"), (650, "次の区切りの話")])
        #expect(result.phrases.map(\.text) == ["この区切りの話"])
    }

    @Test func aStretchIsTakenWholeFromOneDeviceInTimeOrder() {
        let result = choose([(31, "あ"), (50, "い"), (70, "Watchだけ")],
                            [(32, "長くはっきり聞こえた文"), (45, "続きの文もはっきり"), (65, "")])
        #expect(result.phrases.map(\.text) == ["長くはっきり聞こえた文", "続きの文もはっきり", "Watchだけ"])
    }

    @Test func onlyWhatTheWatchDidNotRecordIsLeftForTheIPhoneAlone() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        let watch = [(start: t0.addingTimeInterval(-600), end: t0.addingTimeInterval(120))]
        let phrases: [P] = [(30, "Watch も録っていた"), (119.9, "境目の手前"), (120, "境目から先"), (400, "iPhone だけ")]
        let left = MicChoice.uncovered(phrases, pieceStart: t0, firstPieces: watch, start: { $0.start })
        #expect(left.map(\.text) == ["境目から先", "iPhone だけ"])
    }
}
