import Foundation
import Testing
@testable import JSocial

@Suite("AccountSaveErrorText")
struct AccountSaveErrorTextTests {
    @Test
    func eachKnownFailureHasItsOwnReason() {
        let texts = [
            AccountSaveErrorText.message(for: AccountStoreError.invalidDraft),
            AccountSaveErrorText.message(for: AccountStoreError.invalidIcon),
            AccountSaveErrorText.message(for: AccountStoreError.accountNotFound(UUID())),
        ]
        #expect(Set(texts).count == texts.count)
        #expect(texts.allSatisfy { !$0.contains("display name") })
    }

    @Test
    func diskFailureSaysSoAndIncludesTheSystemReason() {
        let error = CocoaError(.fileWriteNoPermission)
        let text = AccountSaveErrorText.message(for: error)
        #expect(text.contains("could not save"))
        #expect(text.contains(error.localizedDescription))
    }
}
