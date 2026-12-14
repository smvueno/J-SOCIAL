import AppKit
import Foundation
import Testing
@testable import JSocial

@Suite("SVGImageRendererGuards")
struct SVGImageRendererGuardTests {
    @Test
    @MainActor
    func singleShotDeliversOnlyTheFirstValue() {
        var delivered: [Int] = []
        let shot = SingleShot<Int> { delivered.append($0) }
        #expect(!shot.hasFired)
        shot.fire(1)
        shot.fire(2)
        #expect(delivered == [1])
        #expect(shot.hasFired)
    }

    @Test
    @MainActor
    func armedTimeoutDeliversFallbackOnce() async throws {
        var delivered: [Int?] = []
        let shot = SingleShot<Int?> { delivered.append($0) }
        shot.arm(after: 0.01, fallback: nil)
        for _ in 0..<500 where !shot.hasFired {
            try await Task.sleep(for: .milliseconds(10))
        }
        shot.fire(7)
        #expect(delivered.count == 1)
        #expect(delivered.first == .some(nil))
    }

    @Test
    @MainActor
    func fireBeforeTimeoutCancelsFallback() async throws {
        var delivered: [Int?] = []
        let shot = SingleShot<Int?> { delivered.append($0) }
        shot.arm(after: 0.05, fallback: nil)
        shot.fire(7)
        try await Task.sleep(for: .milliseconds(150))
        #expect(delivered.count == 1)
        #expect(delivered.first == .some(7))
    }

    @Test
    func pixelProcessorClearsOpaqueWhiteAndKeepsColour() throws {
        let pixels: [UInt8] = [255, 255, 255, 255, 255, 0, 0, 255]
        let image = try #require(pixels.withUnsafeBytes { raw -> CGImage? in
            CGContext(
                data: UnsafeMutableRawPointer(mutating: raw.baseAddress),
                width: 2, height: 1, bitsPerComponent: 8, bytesPerRow: 8,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.makeImage()
        })
        let png = try #require(SVGPixelProcessor.pngData(from: image, size: CGSize(width: 2, height: 1)))
        let rep = try #require(NSBitmapImageRep(data: png))
        #expect(try #require(rep.colorAt(x: 0, y: 0)).alphaComponent == 0)
        #expect(try #require(rep.colorAt(x: 1, y: 0)).alphaComponent == 1)
    }
}
