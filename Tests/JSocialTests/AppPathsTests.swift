import Foundation
import Testing
@testable import JSocial

@Suite("AppPaths")
struct AppPathsTests {
    @Test
    func dataFolderLocationMatchesTheDataFolderWithoutCreatingIt() throws {
        let root = try TestSupport.temporaryDirectory()
        let fileManager = TestSupport.IsolatedAppSupportFileManager(root: root)

        let location = AppPaths.dataFolderLocation(fileManager: fileManager)
        #expect(!FileManager.default.fileExists(atPath: location.path))
        #expect(try AppPaths.applicationSupportDirectory(fileManager: fileManager) == location)
    }
}
