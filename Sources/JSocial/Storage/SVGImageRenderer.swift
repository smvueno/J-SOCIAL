import Foundation
import WebKit

/// Renders an SVG byte payload to PNG via an off-screen `WKWebView`. Returns `nil`
/// on any failure; callers fall back to skipping the icon (no silent half-state).
@MainActor
enum SVGImageRenderer {
    /// Default render size — dock retina targets square pixels.
    static let defaultRenderSize: Int = 1024
    /// Upper bound for one render; a web view that never reports back is abandoned.
    static let renderTimeout: Double = 8

    static func render(svg: Data, size: Int = defaultRenderSize) async -> Data? {
        guard !svg.isEmpty else { return nil }
        let html = wrapInHTML(svg: svg, size: size)
        let configuration = WKWebViewConfiguration()
        configuration.suppressesIncrementalRendering = true
        let frame = NSRect(x: 0, y: 0, width: size, height: size)
        let webView = WKWebView(frame: frame, configuration: configuration)
        webView.isHidden = true
        // macOS WebKit defaults to an opaque-white backing layer that bleeds into
        // snapshots. Opt into transparency via the documented SPI key and force
        // the layer's CGColor to clear. Without this the PNG has a white halo.
        webView.setValue(true, forKey: "drawsTransparentBackground")
        if let layer = webView.layer {
            layer.backgroundColor = NSColor.clear.cgColor
            layer.isOpaque = false
        }
        webView.setValue(NSColor.clear, forKey: "backgroundColor")
        return await withCheckedContinuation { continuation in
            let bag = RenderBag(webView: webView) { png in
                continuation.resume(returning: png)
            }
            bag.start(html: html)
        }
    }

    private static func wrapInHTML(svg: Data, size: Int) -> String {
        let safe = String(data: svg, encoding: .utf8) ?? ""
        return """
        <!doctype html><html><head><style>
        html,body{margin:0;padding:0;background:transparent;}
        img{width:\(size)px;height:\(size)px;display:block;background:transparent;}
        </style></head><body><img src="data:image/svg+xml;utf8,\(urlEncode(safe))"/></body></html>
        """
    }

    private static func urlEncode(_ s: String) -> String {
        var out = String()
        out.reserveCapacity(s.count)
        for byte in s.utf8 {
            if (0x30...0x39).contains(byte)
                || (0x41...0x5A).contains(byte)
                || (0x61...0x7A).contains(byte)
                || byte == 0x2D || byte == 0x5F || byte == 0x2E || byte == 0x7E
            {
                out.append(Character(UnicodeScalar(byte)))
            } else {
                out.append(String(format: "%%%02X", byte))
            }
        }
        return out
    }
}

/// Delivers a value at most once, either from `fire` or from the `arm` fallback.
@MainActor
final class SingleShot<Value: Sendable> {
    private var completion: ((Value) -> Void)?
    private var timeoutTask: Task<Void, Never>?

    init(_ completion: @escaping (Value) -> Void) {
        self.completion = completion
    }

    var hasFired: Bool { completion == nil }

    func fire(_ value: Value) {
        guard let completion else { return }
        self.completion = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        completion(value)
    }

    func arm(after seconds: Double, fallback: Value) {
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.fire(fallback)
        }
    }
}

@MainActor
private final class RenderBag: NSObject, WKNavigationDelegate {
    static var live: [ObjectIdentifier: RenderBag] = [:]

    private let webView: WKWebView
    private var shot: SingleShot<Data?>!

    init(webView: WKWebView, completion: @escaping (Data?) -> Void) {
        self.webView = webView
        super.init()
        shot = SingleShot { [unowned self] png in
            teardown()
            completion(png)
        }
    }

    func start(html: String) {
        Self.live[ObjectIdentifier(self)] = self
        webView.navigationDelegate = self
        shot.arm(after: SVGImageRenderer.renderTimeout, fallback: nil)
        webView.loadHTMLString(html, baseURL: nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let config = WKSnapshotConfiguration()
        config.afterScreenUpdates = true
        config.rect = webView.bounds
        webView.takeSnapshot(with: config) { [weak self] image, _ in
            guard let image, image.size.width > 0, image.size.height > 0,
                  let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
            else {
                self?.shot.fire(nil)
                return
            }
            let snapshot = Snapshot(image: cgImage, size: image.size)
            Task.detached(priority: .utility) {
                let png = SVGPixelProcessor.pngData(from: snapshot.image, size: snapshot.size)
                await self?.shot.fire(png)
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: Error
    ) {
        shot.fire(nil)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        shot.fire(nil)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        shot.fire(nil)
    }

    private func teardown() {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.removeFromSuperview()
        Self.live.removeValue(forKey: ObjectIdentifier(self))
    }

    /// CGImage is immutable; this only carries it to the pixel-processing task.
    private struct Snapshot: @unchecked Sendable {
        let image: CGImage
        let size: CGSize
    }
}

enum SVGPixelProcessor {
    static func pngData(from image: CGImage, size: CGSize) -> Data? {
        let width = Int(max(size.width, 1))
        let height = Int(max(size.height, 1))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 32
        ), let ctx = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else { return nil }
        ctx.setBlendMode(.copy)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        stripWhiteBackground(rep: rep)
        return rep.representation(using: .png, properties: [:])
    }

    /// SVG bg should be transparent, but `WKWebView.snapshot` on macOS still
    /// fills empty pixels with white when `drawsTransparentBackground` doesn't
    /// fully take. Erase any pixel that is effectively white (>245 all channels)
    /// AND has alpha==opaque — i.e. it's the spillover background, not the
    /// SVG's own white strokes.
    static func stripWhiteBackground(rep: NSBitmapImageRep) {
        let width = rep.pixelsWide
        let height = rep.pixelsHigh
        guard let data = rep.bitmapData else { return }
        let bytesPerPixel = rep.samplesPerPixel
        let bytesPerRow = rep.bytesPerRow
        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let a = bytesPerPixel >= 4 ? data[offset + 3] : 255
                if a > 0, data[offset] > 245, data[offset + 1] > 245, data[offset + 2] > 245 {
                    data[offset + 3] = 0
                }
            }
        }
    }
}
