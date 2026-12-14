import Foundation
import Testing
@testable import JSocial

@Suite("PreferencesStoreCorrupt")
struct PreferencesStoreCorruptTests {
    @Test
    func corruptFileIsMovedAside() throws {
        let dir = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fileURL = dir.appendingPathComponent("preferences.json")
        try Data("not-json".utf8).write(to: fileURL)

        _ = PreferencesStore(fileURL: fileURL, createIfMissing: true)

        let backups = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("preferences.json.corrupt-") }
        #expect(backups.count == 1)
        #expect(try Data(contentsOf: dir.appendingPathComponent(backups[0])) == Data("not-json".utf8))
    }
}
