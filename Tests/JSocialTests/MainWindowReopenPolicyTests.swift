import Foundation
import Testing
@testable import JSocial

@Suite("MainWindowReopenPolicy")
struct MainWindowReopenPolicyTests {
    @Test
    func noMainWindowOpensNew() {
        #expect(
            MainWindowReopenPolicy.action(hasMainWindow: false, isMiniaturized: false) == .openNew
        )
        #expect(
            MainWindowReopenPolicy.action(hasMainWindow: false, isMiniaturized: true) == .openNew
        )
    }

    @Test
    func miniaturizedMainDeminiaturizes() {
        #expect(
            MainWindowReopenPolicy.action(hasMainWindow: true, isMiniaturized: true)
                == .deminiaturizeAndFront
        )
    }

    @Test
    func existingMainOrdersFront() {
        #expect(
            MainWindowReopenPolicy.action(hasMainWindow: true, isMiniaturized: false) == .orderFront
        )
    }

    @Test
    func mainSceneIdIsStable() {
        #expect(MainWindowScene.id == "jsocial.main")
    }
}
