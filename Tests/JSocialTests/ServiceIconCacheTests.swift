import Foundation
import Testing
@testable import JSocial

@Suite("ServiceIconCache")
struct ServiceIconCacheTests {
    @Test
    func writeAndReadRoundTrips() throws {
        let slug = "jsocial_cache_test_\(UUID().uuidString.prefix(8))".lowercased()
        let payload = Data("<svg xmlns=\"http://www.w3.org/2000/svg\"/>".utf8)
        ServiceIconCache.writeSVG(payload, forSlug: slug)
        defer {
            try? FileManager.default.removeItem(at: ServiceIconCache.svgURL(forSlug: slug)!)
            try? FileManager.default.removeItem(at: ServiceIconCache.pngURL(forSlug: slug)!)
        }
        let read = ServiceIconCache.cachedSVG(forSlug: slug)
        #expect(read?.data == payload)
    }

    @Test
    func missingSlugReturnsNil() throws {
        #expect(ServiceIconCache.cachedPNG(forSlug: "does-not-exist-\(UUID().uuidString.prefix(8))") == nil)
    }

    @Test
    func pngAndSvgLandInSeparateFiles() throws {
        let slug = "jsocial_cache_test_\(UUID().uuidString.prefix(8))".lowercased()
        // Real PNG signature (8 bytes) so the magic-byte check passes.
        let pngHeader = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00])
        ServiceIconCache.writeSVG(Data("<svg/>".utf8), forSlug: slug)
        ServiceIconCache.writePNG(pngHeader, forSlug: slug)
        defer {
            try? FileManager.default.removeItem(at: ServiceIconCache.svgURL(forSlug: slug)!)
            try? FileManager.default.removeItem(at: ServiceIconCache.pngURL(forSlug: slug)!)
        }
        #expect(ServiceIconCache.cachedSVG(forSlug: slug)?.data == Data("<svg/>".utf8))
        #expect(ServiceIconCache.cachedPNG(forSlug: slug)?.data == pngHeader)
    }

    @Test
    func bogusPngCacheIsRejected() throws {
        let slug = "jsocial_cache_test_bogus_\(UUID().uuidString.prefix(8))".lowercased()
        ServiceIconCache.writePNG(Data("svg".utf8), forSlug: slug)
        defer {
            try? FileManager.default.removeItem(at: ServiceIconCache.pngURL(forSlug: slug)!)
        }
        #expect(ServiceIconCache.cachedPNG(forSlug: slug) == nil)
    }

    @Test
    func bogusSvgCacheIsRejected() throws {
        let slug = "jsocial_cache_test_bogus_\(UUID().uuidString.prefix(8))".lowercased()
        ServiceIconCache.writeSVG(Data("instagram".utf8), forSlug: slug)
        defer {
            try? FileManager.default.removeItem(at: ServiceIconCache.svgURL(forSlug: slug)!)
        }
        #expect(ServiceIconCache.cachedSVG(forSlug: slug) == nil)
    }
}
