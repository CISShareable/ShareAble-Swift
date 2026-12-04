import SwiftUI

/// Bilingual (English / 繁體中文) privacy policy. Each section gives the
/// English text followed by the Traditional Chinese text.
///
/// Keep this accurate to what the app actually does. If you add a feature
/// that collects or shows new data, update this file.
struct PrivacyPolicyView: View {
    var body: some View {
        LegalDocumentView(
            title: "Privacy Policy",
            lastUpdated: "December 4, 2026 / 2026年12月4日",
            sections: [
                LegalSection(
                    heading: nil,
                    body: "Shareable is a donation-sharing app for the Chinese International School (CIS) community. This Privacy Policy explains what information the app collects, who can see it, how it is stored, and the choices you have. By using Shareable, you agree to the practices described here.\nShareable 是為漢基國際學校（CIS）社群而設的物品捐贈分享應用程式。本《隱私權政策》說明本應用程式收集哪些資訊、誰可以看到這些資訊、資訊如何儲存，以及您可作出的選擇。使用 Shareable 即表示您同意本政策所述的做法。"
                ),
                LegalSection(
                    heading: "1. Information We Collect / 1. 我們收集的資訊",
                    body: """
                    1.1 Account information / 1.1 帳戶資訊
                    • Your CIS email address and password, used only to sign in. Your password is handled by Google Firebase Authentication; we never see or store it.
                    • A username you choose.
                    • Your year level, worked out from the graduation year in your student email address.
                    • A profile photo, if you choose to add one.
                    • 您的 CIS 電子郵件地址及密碼，只用於登入。密碼由 Google Firebase 驗證服務處理，我們不會看到或儲存您的密碼。
                    • 您自行選擇的使用者名稱。
                    • 您的年級，根據學生電子郵件地址中的畢業年份推算。
                    • 您選擇上傳的個人頭像（如有）。

                    1.2 Activity in the app / 1.2 應用程式內的活動
                    • Items you list: name, quantity, category, suggested year levels, photo and upload date.
                    • Items you reserve, and whether a donation has been completed.
                    • Ratings (1–5 stars) given after a donation is completed.
                    • Reports you send about a listing or user (the reason and any details you write), and the list of users you have blocked.
                    • 您刊登的物品：名稱、數量、類別、建議年級、相片及上傳日期。
                    • 您預訂的物品，以及捐贈是否已完成。
                    • 捐贈完成後所給予的評分（1 至 5 顆星）。
                    • 您就物品或使用者提交的舉報（原因及您填寫的詳情），以及您已封鎖的使用者名單。

                    1.3 On your device only / 1.3 只儲存於您的裝置
                    Your language choice (English or 繁體中文) is saved on your device and is not sent to us.
                    您的語言選擇（English 或繁體中文）只會儲存在您的裝置上，不會傳送給我們。

                    1.4 What we do NOT collect / 1.4 我們不會收集的資訊
                    We do not collect phone numbers, postal addresses, location, payment details, contacts, or advertising identifiers. Shareable has no advertising and no third-party analytics.
                    我們不會收集電話號碼、郵寄地址、位置、付款資料、通訊錄或廣告識別碼。Shareable 不含廣告，亦不使用第三方分析服務。
                    """
                ),
                LegalSection(
                    heading: "2. Who Can See Your Information / 2. 誰可以看到您的資訊",
                    body: """
                    • Other signed-in Shareable users can see your username, year level, profile photo, the items you list, the donations you have completed, and your average rating.
                    • When you reserve an item, its owner can see your username.
                    • Your email address is NOT shown to other users. Only you can see it, on your own profile.
                    • People who are not signed in with a verified CIS account cannot see anything in the app.
                    • Your list of blocked users is visible only to you. Reports are seen only by the Shareable team; the person you report is not told who reported them.
                    • 其他已登入的 Shareable 使用者可以看到您的使用者名稱、年級、個人頭像、您刊登的物品、您已完成的捐贈及您的平均評分。
                    • 當您預訂物品時，物主可以看到您的使用者名稱。
                    • 您的電子郵件地址不會向其他使用者顯示，只有您本人可在自己的個人檔案中看到。
                    • 未以經驗證的 CIS 帳戶登入的人士，無法查看應用程式內的任何內容。
                    • 您的封鎖名單只有您本人可以看到。舉報只會由 Shareable 團隊查閱，被舉報的人不會知道舉報者是誰。
                    """
                ),
                LegalSection(
                    heading: "3. How We Use Your Information / 3. 我們如何使用您的資訊",
                    body: """
                    We use your information only to run Shareable: to sign you in, to confirm you are a member of the CIS community, to show listings and profiles, to manage reservations and ratings, and to keep the app safe (for example, investigating reports of misuse). We do not sell your information or use it for marketing.
                    我們只會為營運 Shareable 而使用您的資訊：讓您登入、確認您是 CIS 社群成員、顯示刊登物品及個人檔案、處理預訂與評分，以及維護應用程式安全（例如調查濫用舉報）。我們不會出售您的資訊，亦不會將其用作市場推廣。
                    """
                ),
                LegalSection(
                    heading: "4. Where Your Information Is Stored / 4. 資訊的儲存地點",
                    body: """
                    Shareable uses Google Firebase (Authentication, Cloud Firestore and Cloud Storage) to store data. Google may store and process this data on servers outside Hong Kong. Google acts as our service provider and handles the data under its own security and privacy terms.
                    Shareable 使用 Google Firebase（Authentication、Cloud Firestore 及 Cloud Storage）儲存資料。Google 可能會在香港以外的伺服器儲存及處理這些資料。Google 作為我們的服務供應商，按其本身的安全及私隱條款處理這些資料。
                    """
                ),
                LegalSection(
                    heading: "5. How We Protect Your Information / 5. 我們如何保護您的資訊",
                    body: """
                    • Only accounts with a verified CIS email address can use the app.
                    • Server-side security rules control who can read or change data. For example, only an item's owner can close it, and only the person who received an item can rate it, once.
                    • Images can only be uploaded by signed-in users, are limited in size, and are only loaded from Shareable's own storage.
                    • All data is sent over encrypted (HTTPS) connections.
                    No system is completely secure, but we take reasonable steps to protect your information.
                    • 只有經驗證 CIS 電子郵件地址的帳戶才可使用本應用程式。
                    • 伺服器端的安全規則控制誰可以讀取或更改資料，例如只有物主可以關閉其物品，而只有收到物品的人可以評分一次。
                    • 只有已登入的使用者可以上傳圖片，圖片大小有限制，且只會從 Shareable 自己的儲存空間載入。
                    • 所有資料均經加密（HTTPS）連線傳送。
                    沒有任何系統是絕對安全的，但我們會採取合理措施保護您的資訊。
                    """
                ),
                LegalSection(
                    heading: "6. Keeping and Deleting Your Information / 6. 資訊的保存與刪除",
                    body: """
                    We keep your account and listings while your account is active. You can change your username and profile photo, or delete a listing, at any time in the app.
                    You can delete your account at any time in Settings › Account › Delete account. This immediately and permanently deletes your profile, username and profile photo, all items you have listed and their photos, any reservations you have not yet received, your list of blocked users, and your sign-in account. Ratings you gave stay on the items you received, without your name. Reports you sent are kept so the team can finish reviewing them.
                    To get a copy of your information, or if you cannot sign in to delete your account, email shareable@cis.edu.hk from your CIS address. We will respond within 40 days, in line with Hong Kong's Personal Data (Privacy) Ordinance.
                    在您的帳戶有效期間，我們會保留您的帳戶及刊登資料。您可隨時在應用程式內更改使用者名稱及個人頭像，或刪除刊登的物品。
                    您可隨時在「設定 › 帳戶 › 刪除帳戶」刪除您的帳戶。這會即時並永久刪除您的個人檔案、使用者名稱及個人頭像、您刊登的所有物品及其相片、尚未收到的預約、您的封鎖名單，以及您的登入帳戶。您給予的評分會保留在您收到的物品上，但不會顯示您的名稱。您提交的舉報會被保留，以便團隊完成審閱。
                    如欲索取您的資料副本，或無法登入以刪除帳戶，請以您的 CIS 電子郵件地址發送電郵至 shareable@cis.edu.hk。我們會按照香港《個人資料（私隱）條例》在 40 日內回覆。
                    """
                ),
                LegalSection(
                    heading: "7. Students / 7. 學生使用者",
                    body: """
                    Shareable is intended for members of the CIS community, including students under 18. Please do not include personal contact details (such as phone numbers or home addresses) in item names, descriptions or photos. Arrange handovers at school.
                    Shareable 供 CIS 社群成員使用，包括未滿 18 歲的學生。請勿在物品名稱、描述或相片中加入個人聯絡資料（例如電話號碼或住址）。請在學校內安排交收物品。
                    """
                ),
                LegalSection(
                    heading: "8. Changes and Contact / 8. 政策變更及聯絡我們",
                    body: """
                    We may update this Privacy Policy. The "Last Updated" date at the top shows when it last changed. If you have questions or concerns about your privacy, contact us at shareable@cis.edu.hk.
                    我們可能會更新本《隱私權政策》。頁首的「最後更新」日期顯示政策最近一次的更改時間。如對您的私隱有任何疑問或關注，請聯絡我們：shareable@cis.edu.hk。
                    """
                ),
                LegalSection(
                    heading: nil,
                    body: "If the English and Chinese versions differ, the English version prevails.\n如中英文版本有任何不一致，以英文版本為準。"
                ),
            ]
        )
    }
}
