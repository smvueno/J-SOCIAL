import Testing
@testable import JSocial

@Suite("UnreadBadgeFormatting")
struct UnreadBadgeFormattingTests {
    @Test
    func zeroHidesBadge() {
        #expect(UnreadBadgeFormatting.label(for: 0) == nil)
        #expect(UnreadBadgeFormatting.label(for: -3) == nil)
    }

    @Test
    func singleDigitShowsCount() {
        #expect(UnreadBadgeFormatting.label(for: 1) == "1")
        #expect(UnreadBadgeFormatting.label(for: 9) == "9")
    }

    @Test
    func multiDigitShowsCountUntilCap() {
        #expect(UnreadBadgeFormatting.label(for: 10) == "10")
        #expect(UnreadBadgeFormatting.label(for: 99) == "99")
        #expect(UnreadBadgeFormatting.label(for: 100) == "99+")
        #expect(UnreadBadgeFormatting.label(for: 1234) == "99+")
    }
}
