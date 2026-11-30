import Foundation
import Testing
@testable import Pushly

/// アプリ内のお知らせを、誰に・いつ出すか。
@MainActor
struct AppNoticeTests {
    private let defaults: UserDefaults
    private let suiteName = "AppNoticeTests-\(UUID().uuidString)"

    private let notice13 = AppNotice(version: "1.3", title: "1.3", items: [])
    private let notice14 = AppNotice(version: "1.4", title: "1.4", items: [])
    private let notice15 = AppNotice(version: "1.5", title: "1.5", items: [])

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    /// 以前の版を一度でも起動した人の端末を再現する
    private func simulateLegacyUser() {
        defaults.set(true, forKey: AppNoticeGate.legacyLaunchMarkerKey)
    }

    // MARK: - バージョンの比べ方

    @Test func バージョンは数字として比べる() {
        #expect(AppNoticeGate.isVersion("1.2.1", olderThan: "1.3"))
        #expect(AppNoticeGate.isVersion("1.9", olderThan: "1.10"))
        #expect(AppNoticeGate.isVersion("1.3", olderThan: "2.0"))
        #expect(!AppNoticeGate.isVersion("1.3", olderThan: "1.3"))
        #expect(!AppNoticeGate.isVersion("1.3", olderThan: "1.3.0"))
        #expect(!AppNoticeGate.isVersion("1.10", olderThan: "1.9"))
    }

    // MARK: - 誰に出すか

    @Test func アップデートした人には1回だけ出す() {
        simulateLegacyUser()
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3")
        let shown = AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.3", notices: [notice13])
        #expect(shown == notice13)

        AppNoticeGate.markSeen(notice13, defaults: defaults)
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3")
        #expect(AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.3", notices: [notice13]) == nil)
    }

    @Test func 閉じるまでは次に開いたときも出す() {
        simulateLegacyUser()
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3")
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3")
        #expect(AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.3", notices: [notice13]) == notice13)
    }

    @Test func 新しく入れた人には出さない() {
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3")
        // 同じ起動の中で、古い版と同じ記録が新しく書かれても判定は変わらない
        simulateLegacyUser()
        #expect(AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.3", notices: [notice13]) == nil)
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3")
        #expect(AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.3", notices: [notice13]) == nil)
    }

    @Test func 新しく入れた人にも次のアップデートからは出す() {
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3")
        simulateLegacyUser()
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.4")
        let notices = [notice14, notice13]
        #expect(AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.4", notices: notices) == notice14)
    }

    // MARK: - どれを出すか

    @Test func お知らせのない小さな更新では出さない() {
        simulateLegacyUser()
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3")
        AppNoticeGate.markSeen(notice13, defaults: defaults)
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3.1")
        #expect(AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.3.1", notices: [notice13]) == nil)
    }

    @Test func いくつも飛ばして更新したら最新の1つだけ出す() {
        simulateLegacyUser()
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.5")
        let notices = [notice15, notice14, notice13]
        let shown = AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.5", notices: notices)
        #expect(shown == notice15)

        AppNoticeGate.markSeen(notice15, defaults: defaults)
        #expect(AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.5", notices: notices) == nil)
    }

    @Test func 先に書いた次の版のお知らせは今の版では出さない() {
        simulateLegacyUser()
        AppNoticeGate.prepareOnLaunch(defaults: defaults, currentVersion: "1.3")
        let notices = [notice14, notice13]
        #expect(AppNoticeGate.noticeToShow(defaults: defaults, currentVersion: "1.3", notices: notices) == notice13)
    }

    // MARK: - お知らせの中身

    @Test func お知らせは新しい順に並び重複がない() {
        let versions = AppNotices.all.map(\.version)
        #expect(!versions.isEmpty)
        #expect(Set(versions).count == versions.count)
        for (newer, older) in zip(versions, versions.dropFirst()) {
            #expect(AppNoticeGate.isVersion(older, olderThan: newer))
        }
        for notice in AppNotices.all {
            #expect(!notice.title.isEmpty)
            #expect(!notice.items.isEmpty)
            // 一言は無くてもよいが、入れるなら空にしない
            #expect(notice.lead.map { !$0.isEmpty } ?? true)
        }
    }
}
