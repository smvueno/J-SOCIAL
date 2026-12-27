import Foundation

/// Global junk floor + optional per-recipe minimum (e.g. Gmail letter avatars),
/// plus the size cap, image-type check and URL guard for page-supplied pictures.
enum ProfilePictureAcceptPolicy {
    static let globalMinBytes = 1_200
    static let maxBytes = 5_000_000
    /// Longest base64 payload that can decode to at most `maxBytes`.
    static let maxBase64Length = (maxBytes + 2) / 3 * 4

    static func isWithinSizeCap(byteCount: Int) -> Bool {
        byteCount <= maxBytes
    }

    /// PNG, JPEG, GIF, WebP, HEIC or AVIF, judged by magic bytes, within the size cap.
    static func isAllowedImage(_ data: Data) -> Bool {
        guard isWithinSizeCap(byteCount: data.count) else { return false }
        let b = [UInt8](data.prefix(12))
        if b.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return true }
        if b.starts(with: [0xFF, 0xD8, 0xFF]) { return true }
        if b.starts(with: Array("GIF87a".utf8)) || b.starts(with: Array("GIF89a".utf8)) { return true }
        guard b.count == 12 else { return false }
        if b.starts(with: Array("RIFF".utf8)), Array(b[8..<12]) == Array("WEBP".utf8) { return true }
        // HEIC / AVIF: ISO media container with an image brand.
        let brand = String(decoding: b[8..<12], as: UTF8.self)
        return Array(b[4..<8]) == Array("ftyp".utf8)
            && ["heic", "heix", "heif", "mif1", "avif"].contains(brand)
    }

    /// Category logged when the bridge drops a picture; `nil` when it is accepted.
    static func rejectionReason(for data: Data) -> String? {
        if !isWithinSizeCap(byteCount: data.count) { return "too-large" }
        return isAllowedImage(data) ? nil : "not-image"
    }

    /// https only, no userinfo, host not loopback/private/link-local/local.
    /// Also the check applied to every redirect target.
    static func isAllowedFetchURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https" else { return false }
        guard url.user == nil, url.password == nil else { return false }
        guard let host = url.host, !host.isEmpty else { return false }
        return isAllowedHost(host)
    }

    static func isAllowedHost(_ host: String) -> Bool {
        var bare = host.lowercased()
        if bare.hasPrefix("["), bare.hasSuffix("]") {
            bare = String(bare.dropFirst().dropLast())
        }
        while bare.hasSuffix(".") { bare.removeLast() }
        if bare.isEmpty { return false }
        if bare == "localhost" || bare.hasSuffix(".localhost") { return false }
        if bare == "local" || bare.hasSuffix(".local") { return false }
        if bare.contains(":") {
            let address = bare.split(separator: "%", maxSplits: 1, omittingEmptySubsequences: false)[0]
            var v6 = in6_addr()
            guard inet_pton(AF_INET6, String(address), &v6) == 1 else { return false }
            return !isBlockedIPv6(withUnsafeBytes(of: v6) { Array($0) })
        }
        var v4 = in_addr()
        if inet_aton(bare, &v4) != 0 {
            return !isBlockedIPv4(withUnsafeBytes(of: v4) { Array($0) })
        }
        return true
    }

    private static func isBlockedIPv4(_ o: [UInt8]) -> Bool {
        let (a, b) = (o[0], o[1])
        if a == 0 || a == 10 || a == 127 { return true }
        if a == 169 && b == 254 { return true }
        if a == 172 && (16...31).contains(b) { return true }
        if a == 192 && b == 168 { return true }
        if a == 100 && (64...127).contains(b) { return true }
        return a >= 224
    }

    private static func isBlockedIPv6(_ o: [UInt8]) -> Bool {
        if o.allSatisfy({ $0 == 0 }) { return true }
        if o[0..<15].allSatisfy({ $0 == 0 }) && o[15] == 1 { return true }
        if o[0] == 0xFE && (o[1] & 0xC0) == 0x80 { return true }
        if (o[0] & 0xFE) == 0xFC { return true }
        if o[0] == 0xFF { return true }
        if o[0..<10].allSatisfy({ $0 == 0 }) && o[10] == 0xFF && o[11] == 0xFF {
            return isBlockedIPv4(Array(o[12..<16]))
        }
        return false
    }

    /// `"too-small"` below the global floor or the recipe's `minProfilePictureBytes`; `nil` when the size is fine.
    static func sizeRejectionReason(byteCount: Int, recipeMinBytes: Int?) -> String? {
        if byteCount < globalMinBytes { return "too-small" }
        if let recipeMinBytes, byteCount < recipeMinBytes { return "too-small" }
        return nil
    }

    /// Capture may always refresh the on-disk profile file; the dock only shows
    /// it when the user explicitly chose Profile picture — never auto-flip
    /// Service icon / SF Symbol / custom / monogram.
    static func shouldRevealOnDock(iconSource: AccountIconSource) -> Bool {
        iconSource == .profilePicture
    }
}
