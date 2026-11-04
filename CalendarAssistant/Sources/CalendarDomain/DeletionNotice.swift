import Foundation

/// What deleting a day's audio on the Mac will do, said as it is (2026-11-01). The iPhone deletes its copy only when it
/// learns of the deletion through the shared folder; without one, the confirmation used to promise more than happened.
public enum DeletionNotice {
    /// The confirmation before deleting. `day` is the date as shown to the user.
    public static func confirmation(day: String, untranscribed: Int, sharedFolder: Bool) -> String {
        var message = ""
        if untranscribed >= 1 {
            message += "まだ文字起こししていない録音が\(untranscribed)件あります。削除すると、このMacでは文字起こしできなくなります。\n\n"
        }
        if sharedFolder {
            message += "\(day)の音声を、このMacと共有フォルダからゴミ箱に移し、iPhoneのコピーも消します。"
        } else {
            message += "\(day)の音声を、このMacからゴミ箱に移します。共有フォルダを設定していないため、iPhoneのコピーは残ります。"
        }
        message += "(Watchからは保存の確認後にすでに消えています)。文字起こしと候補は残ります。"
        return message
    }

    /// The report after deleting.
    public static func done(mac: Int, shared: Int, sharedFolder: Bool) -> String {
        if sharedFolder {
            return "この日の音声をゴミ箱に移しました(このMac \(mac)件、共有フォルダ \(shared)件)。iPhoneのコピーは、iPhoneのアプリが次に開いたときに消えます。文字起こしと候補は残っています。"
        } else {
            return "この日の音声をゴミ箱に移しました(このMac \(mac)件)。共有フォルダを設定していないため、iPhoneのコピーは残っています。文字起こしと候補は残っています。"
        }
    }
}
