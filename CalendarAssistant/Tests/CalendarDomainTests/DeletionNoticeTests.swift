// Local Factory 課題 pm-delete-01 の見える試験と隠し試験(HarnessTasks/pm-delete-01)。
import Testing
@testable import CalendarDomain
@Test fileprivate func withASharedFolderTheIPhoneCopyGoesToo() {
    #expect(DeletionNotice.confirmation(day: "2026/10/27", untranscribed: 0, sharedFolder: true)
            == "2026/10/27の音声を、このMacと共有フォルダからゴミ箱に移し、iPhoneのコピーも消します。(Watchからは保存の確認後にすでに消えています)。文字起こしと候補は残ります。")
    #expect(DeletionNotice.done(mac: 54, shared: 54, sharedFolder: true)
            == "この日の音声をゴミ箱に移しました(このMac 54件、共有フォルダ 54件)。iPhoneのコピーは、iPhoneのアプリが次に開いたときに消えます。文字起こしと候補は残っています。")
}

@Test fileprivate func withoutOneTheIPhoneCopyStays() {
    #expect(DeletionNotice.confirmation(day: "2026/10/27", untranscribed: 0, sharedFolder: false)
            == "2026/10/27の音声を、このMacからゴミ箱に移します。共有フォルダを設定していないため、iPhoneのコピーは残ります。(Watchからは保存の確認後にすでに消えています)。文字起こしと候補は残ります。")
}

@Test fileprivate func holdoutUntranscribedRecordingsAreWarnedFirst() {
    #expect(DeletionNotice.confirmation(day: "10/27", untranscribed: 3, sharedFolder: false)
            == "まだ文字起こししていない録音が3件あります。削除すると、このMacでは文字起こしできなくなります。\n\n10/27の音声を、このMacからゴミ箱に移します。共有フォルダを設定していないため、iPhoneのコピーは残ります。(Watchからは保存の確認後にすでに消えています)。文字起こしと候補は残ります。")
}

@Test fileprivate func holdoutTheReportWithoutAFolderNamesOnlyTheMac() {
    #expect(DeletionNotice.done(mac: 7, shared: 0, sharedFolder: false)
            == "この日の音声をゴミ箱に移しました(このMac 7件)。共有フォルダを設定していないため、iPhoneのコピーは残っています。文字起こしと候補は残っています。")
}

@Test fileprivate func holdoutNoWarningForZeroOrNegative() {
    #expect(!DeletionNotice.confirmation(day: "d", untranscribed: -1, sharedFolder: true).contains("まだ"))
}
