/// The one wording for each keep-alive mode, used everywhere the app shows it.
enum KeepAliveWording {
    static func name(_ mode: AccountKeepAlivePolicy) -> String {
        switch mode {
        case .alwaysWarm: "Always warm"
        case .smartWarm: "Smart warm"
        case .scheduledCheck: "Scheduled check"
        }
    }

    static func summary(_ mode: AccountKeepAlivePolicy) -> String {
        switch mode {
        case .alwaysWarm:
            "Stays loaded all the time, so alerts arrive instantly. Uses the most memory."
        case .smartWarm:
            "Stays loaded while you use it, then sleeps. Instant alerts only while loaded."
        case .scheduledCheck:
            "Closes when you leave and wakes now and then to check for new messages."
        }
    }

    /// Right-click menu action on an account in the top bar.
    static func toggleAction(isAlwaysWarm: Bool) -> String {
        isAlwaysWarm ? "Stop keeping always warm" : "Keep always warm"
    }
}
