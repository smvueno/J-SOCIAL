import AppKit
import Foundation
import Testing
@testable import JSocial

@Suite("SVGImageRenderer")
struct SVGImageRendererTests {
    /// Minimal SVG: a centered red circle on transparent background. If the renderer
    /// snapshots cleanly, the four 1×1 corner pixels must have alpha < 16.
    @Test
    @MainActor
    func cornerAlphaIsTransparent() async {
        let svg = #"""
        <svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
          <circle cx="128" cy="128" r="80" fill="red" />
        </svg>
        """#
        let data = Data(svg.utf8)
        let png = await SVGImageRenderer.render(svg: data, size: 256)
        guard let png else {
            Issue.record("renderer returned nil")
            return
        }
        guard let rep = NSBitmapImageRep(data: png) else {
            Issue.record("not a PNG")
            return
        }
        guard let bytes = rep.bitmapData else {
            Issue.record("no bitmap data")
            return
        }
        let bpr = rep.bytesPerRow
        let spp = rep.samplesPerPixel
        let w = rep.pixelsWide
        let h = rep.pixelsHigh
        #expect(spp == 4)
        for (label, x, y) in [("TL", 1, 1), ("TR", w - 2, 1), ("BL", 1, h - 2), ("BR", w - 2, h - 2)] {
            let o = y * bpr + x * spp
            let a = bytes[o + 3]
            #expect(a < 16, "\(label) alpha=\(a) (expected transparent)")
        }
    }
}
