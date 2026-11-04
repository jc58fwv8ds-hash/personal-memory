// Local Factory 課題 pm-watch-04 の見える試験と隠し試験(HarnessTasks/pm-watch-04)。
import Foundation
import Testing
@testable import SessionDomain
fileprivate let now = Date(timeIntervalSince1970: 1_800_000_000)

@Test fileprivate func forceSendsRecentlySentPieces() {
    let a = UUID(), b = UUID()
    #expect(WatchDelivery.toSend(local: [a, b], outstanding: [], sentAt: [a: now.addingTimeInterval(-60)], now: now, resendAfter: 6 * 3600, force: true) == [a, b])
}

@Test fileprivate func withoutForceTheWaitStays() {
    let a = UUID(), b = UUID()
    #expect(WatchDelivery.toSend(local: [a, b], outstanding: [], sentAt: [a: now.addingTimeInterval(-60)], now: now, resendAfter: 6 * 3600, force: false) == [b])
}

@Test fileprivate func holdoutForceStillSkipsTheQueue() {
    let a = UUID(), b = UUID()
    #expect(WatchDelivery.toSend(local: [a, b], outstanding: [a], sentAt: [:], now: now, resendAfter: 60, force: true) == [b])
}

@Test fileprivate func holdoutForceKeepsTheOrderAndFutureTimesDoNotMatter() {
    let ids = (0..<4).map { _ in UUID() }
    let sent = Dictionary(uniqueKeysWithValues: ids.map { ($0, now.addingTimeInterval(600)) })
    #expect(WatchDelivery.toSend(local: ids.reversed(), outstanding: [], sentAt: sent, now: now, resendAfter: 60, force: true) == ids.reversed())
}

@Test fileprivate func holdoutTheOldFunctionIsUnchanged() {
    let a = UUID()
    #expect(WatchDelivery.toSend(local: [a], outstanding: [], sentAt: [a: now], now: now, resendAfter: 60) == [])
}
