import Foundation
import Testing
@testable import JSocial

@Suite("AccountIconStoreImport")
struct AccountIconStoreImportTests {
    @Test
    func invalidDataKeepsExistingIcon() throws {
        let root = try TestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = TestSupport.IsolatedAppSupportFileManager(root: root)
        let id = UUID()
        let url = try AccountIconStore.iconFileURL(for: id, source: .customImage, fileManager: fm)
        let original = Data("original-icon".utf8)
        try original.write(to: url)

        #expect(throws: AccountStoreError.self) {
            try AccountIconStore.importImage(data: Data("not-an-image".utf8), accountID: id, fileManager: fm)
        }
        #expect(try Data(contentsOf: url) == original)
    }
}
