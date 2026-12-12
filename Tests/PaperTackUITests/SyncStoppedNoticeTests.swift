import Testing
@testable import PaperTackUI

/// What the sync card says when PaperTack's data was removed from iCloud on
/// another device and sync was turned off here.
@MainActor @Suite struct SyncStoppedNoticeTests {
    @Test func whereSyncCanBeTurnedOnTheNoticeSaysHowToUploadAgain() {
        let text = CloudSyncSettingsSections.cloudDeletedText(canTurnOn: true)
        #expect(text.hasPrefix(L10n.syncIssueCloudDeleted))
        #expect(text.hasSuffix(L10n.syncIssueCloudDeletedTurnOn))
    }

    /// A build made without iCloud cannot turn sync on: the advice would
    /// send the reader to a switch that is not there.
    @Test func whereSyncIsNotSetUpTheAdviceIsLeftOut() {
        let text = CloudSyncSettingsSections.cloudDeletedText(canTurnOn: false)
        #expect(text == L10n.syncIssueCloudDeleted)
        #expect(!text.contains(L10n.syncIssueCloudDeletedTurnOn))
    }

    @Test func theReasonAndTheAdviceAreTwoSentences() {
        #expect(!L10n.syncIssueCloudDeleted.contains(L10n.syncIssueCloudDeletedTurnOn))
        #expect(!L10n.syncIssueDismiss.isEmpty)
    }
}
