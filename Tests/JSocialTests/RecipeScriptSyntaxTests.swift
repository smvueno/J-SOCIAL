import Foundation
import JavaScriptCore
import Testing

@Suite
struct RecipeScriptSyntaxTests {
    /// Page scripts cannot run in tests, but a typo must not ship: every bundled recipe script has to parse.
    @Test
    func bundledRecipeScriptsParse() throws {
        let recipes = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/JSocial/Resources/Recipes")
        let files = try #require(FileManager.default.enumerator(at: recipes, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "js" }
        #expect(files.count >= 10)

        let context = try #require(JSGlobalContextCreate(nil))
        defer { JSGlobalContextRelease(context) }
        for file in files {
            let source = JSStringCreateWithCFString(try String(contentsOf: file, encoding: .utf8) as CFString)
            defer { JSStringRelease(source) }
            var exception: JSValueRef?
            let parses = JSCheckScriptSyntax(context, source, nil, 1, &exception)
            #expect(parses, "\(file.lastPathComponent) in \(file.deletingLastPathComponent().lastPathComponent) has a syntax error")
        }
    }
}
