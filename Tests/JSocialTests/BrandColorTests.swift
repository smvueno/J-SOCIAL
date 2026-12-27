import AppKit
import Testing
@testable import JSocial

@Suite("BrandColor")
struct BrandColorTests {
    private func hex(_ color: NSColor, in name: NSAppearance.Name) -> UInt32 {
        var resolved = NSColor.clear
        NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB)!
        }
        let r = UInt32((resolved.redComponent * 255).rounded())
        let g = UInt32((resolved.greenComponent * 255).rounded())
        let b = UInt32((resolved.blueComponent * 255).rounded())
        return r << 16 | g << 8 | b
    }

    @Test
    func lightModeUsesTheDeeperColour() {
        let lime = BrandColor.adaptive(light: 0x5DAA28, dark: 0x87E734)
        #expect(hex(lime, in: .aqua) == 0x5DAA28)
        #expect(hex(lime, in: .darkAqua) == 0x87E734)
    }
}
