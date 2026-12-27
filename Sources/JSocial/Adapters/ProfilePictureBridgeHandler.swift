import Foundation
import WebKit

/// Allowlisted message handler, main frame only: `jsocialProfile` with `{dataURL}` where the
/// value is either a `data:image/...;base64,...` string or an `https://` URL.
/// The bytes are fetched asynchronously on a detached `Task` and delivered
/// via `onCaptured`. URL downloads are best-effort with a 6s inactivity and 15s
/// total timeout.
///
/// Size cap, image-type check and URL/redirect guard live in
/// `ProfilePictureAcceptPolicy`.
final class ProfilePictureBridgeHandler: NSObject, WKScriptMessageHandler {
    static let name = "jsocialProfile"

    var onCaptured: ((UUID, Data) -> Void)?
    /// Best-effort URLSession download. No per-host headers — recipes that need
    /// CDN Referer/cookies should return a data URL (in-page fetch) instead.
    var fetcher: (URL) async -> Data? = { url in
        guard ProfilePictureAcceptPolicy.isAllowedFetchURL(url) else { return nil }
        return await ProfilePictureBridgeHandler.download(ProfilePictureBridgeHandler.makeURLRequest(for: url))
    }

    /// Shared request builder (User-Agent only). Kept public for tests.
    static func makeURLRequest(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 6
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        return request
    }

    private static let fetchSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 15
        return URLSession(
            configuration: config,
            delegate: SafeFetchRedirectDelegate.shared,
            delegateQueue: nil
        )
    }()

    private let accountIDForWebView: (WKWebView) -> UUID?

    init(accountIDForWebView: @escaping (WKWebView) -> UUID?) {
        self.accountIDForWebView = accountIDForWebView
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == Self.name, message.frameInfo.isMainFrame else { return }
        guard let body = message.body as? [String: Any] else { return }
        guard let webView = message.webView else { return }
        guard let accountID = accountIDForWebView(webView) else { return }
        let payload = (body["dataURL"] as? String) ?? (body["url"] as? String) ?? ""
        guard !payload.isEmpty else { return }
        if let data = Self.decodeDataURL(payload) {
            deliver(data, accountID: accountID, webView: webView)
            return
        }
        guard let url = ProfilePictureBridgeHandler.decodeURL(payload) else {
            reject("undecodable", byteCount: payload.utf8.count, accountID: accountID, webView: webView)
            return
        }
        Task { [weak self, weak webView] in
            let data = await self?.fetcher(url)
            await MainActor.run {
                guard let self else { return }
                guard let data else {
                    self.reject("download-failed", byteCount: 0, accountID: accountID, webView: webView)
                    return
                }
                self.deliver(data, accountID: accountID, webView: webView)
            }
        }
    }

    private func deliver(_ data: Data, accountID: UUID, webView: WKWebView?) {
        if let reason = ProfilePictureAcceptPolicy.rejectionReason(for: data) {
            reject(reason, byteCount: data.count, accountID: accountID, webView: webView)
            return
        }
        onCaptured?(accountID, data)
    }

    private func reject(_ reason: String, byteCount: Int, accountID: UUID, webView: WKWebView?) {
        AccountWebViewManager.reportProfileRejection(
            in: webView,
            accountID: accountID,
            reason: reason,
            byteCount: byteCount
        )
    }

    /// Test-friendly decode entry point. Exposes the dataURL decoding logic
    /// without requiring a real `WKScriptMessage`.
    static func decodePayload(_ body: [String: Any]) -> Data? {
        let raw = (body["dataURL"] as? String) ?? (body["url"] as? String) ?? ""
        return Self.decodeDataURL(raw)
    }

    private static func decodeDataURL(_ raw: String) -> Data? {
        guard raw.hasPrefix("data:image/") else { return nil }
        guard let commaIdx = raw.firstIndex(of: ",") else { return nil }
        let header = String(raw[..<commaIdx])
        guard header.contains("base64") else { return nil }
        let payload = raw[raw.index(after: commaIdx)...]
        guard payload.utf8.count <= ProfilePictureAcceptPolicy.maxBase64Length else { return nil }
        return Data(base64Encoded: String(payload))
    }

    static func decodeURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw), ProfilePictureAcceptPolicy.isAllowedFetchURL(url) else { return nil }
        return url
    }

    /// Reads the body incrementally and gives up as soon as it exceeds the cap.
    private static func download(_ request: URLRequest) async -> Data? {
        do {
            let (bytes, response) = try await fetchSession.bytes(for: request)
            if let final = response.url, !ProfilePictureAcceptPolicy.isAllowedFetchURL(final) {
                return nil
            }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return nil
            }
            let cap = ProfilePictureAcceptPolicy.maxBytes
            if response.expectedContentLength > Int64(cap) { return nil }
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count > cap { return nil }
            }
            return data
        } catch {
            return nil
        }
    }
}

/// Follows redirects only when the destination URL also passes `ProfilePictureAcceptPolicy.isAllowedFetchURL`.
private final class SafeFetchRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    static let shared = SafeFetchRedirectDelegate()

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let url = request.url, ProfilePictureAcceptPolicy.isAllowedFetchURL(url) else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}
