import Testing
@testable import JSocial

@Suite("AccountKeepAlivePolicy")
struct AccountKeepAlivePolicyTests {
    @Test
    func startupWarmKeepsAlwaysAndSmartLoaded() {
        #expect(AccountKeepAlivePolicy.alwaysWarm.staysWarmAfterBackgroundCheck(.startupWarm))
        #expect(AccountKeepAlivePolicy.smartWarm.staysWarmAfterBackgroundCheck(.startupWarm))
        #expect(!AccountKeepAlivePolicy.scheduledCheck.staysWarmAfterBackgroundCheck(.startupWarm))
    }

    @Test
    func scheduledWakeUnloadsSmartLikeScheduled() {
        #expect(AccountKeepAlivePolicy.alwaysWarm.staysWarmAfterBackgroundCheck(.scheduledWake))
        #expect(!AccountKeepAlivePolicy.smartWarm.staysWarmAfterBackgroundCheck(.scheduledWake))
        #expect(!AccountKeepAlivePolicy.scheduledCheck.staysWarmAfterBackgroundCheck(.scheduledWake))
    }
}
