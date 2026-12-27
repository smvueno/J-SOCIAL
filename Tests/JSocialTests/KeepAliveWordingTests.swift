import Foundation
import Testing
@testable import JSocial

@Suite("KeepAliveWording")
struct KeepAliveWordingTests {
    @Test
    func modeNamesMatchTheOwnersWords() {
        #expect(AccountKeepAlivePolicy.allCases.map(KeepAliveWording.name)
            == ["Always warm", "Smart warm", "Scheduled check"])
    }

    @Test
    func everyModeHasItsOwnSummary() {
        let summaries = AccountKeepAlivePolicy.allCases.map(KeepAliveWording.summary)
        #expect(Set(summaries).count == summaries.count)
        #expect(summaries.allSatisfy { !$0.isEmpty })
    }

    @Test
    func dockMenuActionNamesTheMode() {
        #expect(KeepAliveWording.toggleAction(isAlwaysWarm: false) == "Keep always warm")
        #expect(KeepAliveWording.toggleAction(isAlwaysWarm: true) == "Stop keeping always warm")
    }

    /// Always warm used to be called "pin" in some places. No text the user reads may say so.
    @Test
    func noUserVisiblePinWording() throws {
        let uiFolder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/JSocial/UI", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: uiFolder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        let pinInText = try Regex(#""[^"\n]*\b[Pp]in(ned|s)?\b[^"\n]*""#)
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in source.matches(of: pinInText) {
                Issue.record("\(file.lastPathComponent): \(source[match.range])")
            }
        }
    }
}
