import Foundation
import Testing
@testable import JSocial

@Suite("BackgroundCheckSlotPolicy")
struct BackgroundCheckSlotPolicyTests {
    @Test
    func untouchedCheckSlotIsRemoved() {
        #expect(BackgroundCheckSlotPolicy.removesCheckSlot(isSameWebView: true, isEphemeral: true))
    }

    @Test
    func slotTheUserOpenedIsKept() {
        #expect(!BackgroundCheckSlotPolicy.removesCheckSlot(isSameWebView: true, isEphemeral: false))
    }

    @Test
    func replacedWebViewIsKept() {
        #expect(!BackgroundCheckSlotPolicy.removesCheckSlot(isSameWebView: false, isEphemeral: true))
        #expect(!BackgroundCheckSlotPolicy.removesCheckSlot(isSameWebView: false, isEphemeral: false))
    }

    private let start = Date(timeIntervalSince1970: 1_000)

    @Test
    func untouchedSlotGetsTheFollowUp() {
        #expect(BackgroundCheckSlotPolicy.ownsSlotAfterCheck(
            isSameWebView: true, isActive: false, idleSinceAtStart: start, idleSinceNow: start
        ))
    }

    @Test
    func accountOnScreenIsLeftAlone() {
        #expect(!BackgroundCheckSlotPolicy.ownsSlotAfterCheck(
            isSameWebView: true, isActive: true, idleSinceAtStart: start, idleSinceNow: start
        ))
    }

    @Test
    func accountOpenedAndLeftDuringTheCheckIsLeftAlone() {
        #expect(!BackgroundCheckSlotPolicy.ownsSlotAfterCheck(
            isSameWebView: true, isActive: false,
            idleSinceAtStart: start, idleSinceNow: start.addingTimeInterval(30)
        ))
    }

    @Test
    func replacedOrRemovedSlotIsLeftAlone() {
        #expect(!BackgroundCheckSlotPolicy.ownsSlotAfterCheck(
            isSameWebView: false, isActive: false, idleSinceAtStart: start, idleSinceNow: start
        ))
        #expect(!BackgroundCheckSlotPolicy.ownsSlotAfterCheck(
            isSameWebView: true, isActive: false, idleSinceAtStart: start, idleSinceNow: nil
        ))
    }
}
