import Foundation

enum BackgroundCheckSlotPolicy {
    /// A check that loaded a sleeping account unloads it afterwards only while the slot is still
    /// its own short-lived one. Opening the account makes the slot the user's (`isEphemeral`
    /// cleared), and a replaced web view belongs to whoever replaced it.
    static func removesCheckSlot(isSameWebView: Bool, isEphemeral: Bool) -> Bool {
        isSameWebView && isEphemeral
    }

    /// A check awaits several times, so moving, parking or adopting the slot afterwards is only
    /// safe while it is the same web view, not on screen, and not opened and left since the check
    /// began (leaving restarts `idleSince`).
    static func ownsSlotAfterCheck(
        isSameWebView: Bool,
        isActive: Bool,
        idleSinceAtStart: Date?,
        idleSinceNow: Date?
    ) -> Bool {
        isSameWebView && !isActive && idleSinceNow != nil && idleSinceNow == idleSinceAtStart
    }
}
