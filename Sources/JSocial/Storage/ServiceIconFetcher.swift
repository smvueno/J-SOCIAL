import AppKit
import Foundation

/// Downloads service-branded icons from Simple Icons (jsDelivr CDN), renders
/// them to PNG once, and caches the results in App Support so subsequent
/// account-adds are instant. One cache file per Simple Icons slug — shared
/// across every account of that service:
///
/// - `icons/_cache/<slug>.svg` — raw download
/// - `icons/_cache/<slug>@1024.png` — pre-rendered PNG
///
/// On `warmCacheIfNeeded()` every recipe with an `iconSlug` gets queued for
/// download + render in parallel (cap 4). After that, the dock renders any
/// account of that slug directly from disk — no per-account file, no
/// re-download, no re-render.
@MainActor
@Observable
final class ServiceIconFetcher {
    static let shared = ServiceIconFetcher()

    /// jsDelivr CDN — Simple Icons is MIT-licensed and free to hotlink.
    private let cdnBase = "https://cdn.jsdelivr.net/npm/simple-icons@v16/icons"
    /// Real Simple Icons SVGs are a few KB; anything far larger is not an icon.
    static let maxSVGBytes = 200_000
    static let requestTimeoutSeconds: TimeInterval = 10

    /// Slugs whose PNG is on disk and ready to render. Reading this from a
    /// SwiftUI body registers an observation, so the dock swaps placeholder
    /// for the real icon the instant each slug finishes downloading.
    /// Hydrated from disk in `init` so already-cached slugs render on the
    /// first frame after launch with no network round-trip.
    private(set) var readySlugs: Set<String> = []
    /// Slugs that failed download/render (shown as error in the dock/editor).
    private(set) var failedSlugs: Set<String> = []
    /// Slugs currently downloading (loading spinner).
    private(set) var inflightSlugs: Set<String> = []

    private let imageCache = NSCache<NSString, NSImage>()
    private let session: URLSession
    private let renderer: (Data) async -> Data?
    private let downloader: ((String) async -> Data?)?
    /// One fetch+render per slug; concurrent callers await the same task.
    private var inflightTasks: [String: Task<Bool, Never>] = [:]

    init(
        session: URLSession = .shared,
        renderer: @escaping (Data) async -> Data? = { svg in
            await SVGImageRenderer.render(svg: svg)
        },
        downloader: ((String) async -> Data?)? = nil
    ) {
        self.session = session
        self.renderer = renderer
        self.downloader = downloader
        hydrateReadySlugs()
    }

    /// Single source of truth — the slug cache. Per-account files are gone;
    /// accounts inherit from this.
    func isReady(slug: String) -> Bool {
        readySlugs.contains(slug.lowercased())
    }

    func didFail(slug: String) -> Bool {
        failedSlugs.contains(slug.lowercased())
    }

    func isInflight(slug: String) -> Bool {
        inflightSlugs.contains(slug.lowercased())
    }

    /// Clear failure + drop disk cache entry, then re-fetch (editor Refresh).
    func refetch(slug: String) async {
        let lower = slug.lowercased()
        guard ServiceIconSlug.isValid(lower) else { return }
        failedSlugs = failedSlugs.subtracting([lower])
        readySlugs = readySlugs.subtracting([lower])
        imageCache.removeObject(forKey: lower as NSString)
        if let png = ServiceIconCache.pngURL(forSlug: lower) {
            try? FileManager.default.removeItem(at: png)
        }
        if let svg = ServiceIconCache.svgURL(forSlug: lower) {
            try? FileManager.default.removeItem(at: svg)
        }
        _ = await prefetchOne(slug: lower)
    }

    /// Returns the rendered PNG for a slug, or nil if it isn't on disk yet.
    /// Caller-side `isReady(slug:)` is what tells SwiftUI to re-render.
    func cachedImage(for slug: String) -> NSImage? {
        let key = slug.lowercased() as NSString
        if let hit = imageCache.object(forKey: key) { return hit }
        guard let cached = ServiceIconCache.cachedPNG(forSlug: slug.lowercased()),
              let image = NSImage(data: cached.data)
        else { return nil }
        imageCache.setObject(image, forKey: key)
        return image
    }

    /// Fetch + render + save. Cache-aware: returns immediately if the slug's
    /// PNG is already on disk; otherwise downloads SVG, renders PNG, writes,
    /// and registers the slug as ready. The slug cache is the single source
    /// of truth — no per-account file is written. Returns nil when the render
    /// step fails (e.g. broken WKWebView install).
    @discardableResult
    func fetchIcon(for account: Account) async -> URL? {
        guard let slug = ServiceIconCatalog.simpleIconsSlug(for: account) else {
            return nil
        }
        if isReady(slug: slug) {
            return ServiceIconCache.pngURL(forSlug: slug)
        }
        let rendered = await prefetchOne(slug: slug)
        return rendered ? ServiceIconCache.pngURL(forSlug: slug) : nil
    }

    /// Walk every known recipe's `iconSlug`; download + render anything missing.
    /// Safe to call repeatedly — already-cached slugs are skipped via `isReady`.
    func warmCacheIfNeeded(
        catalog: RecipeCatalog = .shared,
        parallelism: Int = 4
    ) {
        let slugs = catalog.allRecipes
            .compactMap { $0.iconSlug?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { $0.lowercased() }
            .filter { !$0.isEmpty }
        var seen = Set<String>()
        let unique = slugs.filter { seen.insert($0).inserted }
        let missing = unique.filter { !isReady(slug: $0) }
        guard !missing.isEmpty else { return }
        Task { [weak self] in
            await Self.fillCache(slugs: missing, parallelism: parallelism, fetcher: self)
        }
    }

    private static func fillCache(
        slugs: [String],
        parallelism: Int,
        fetcher: ServiceIconFetcher?
    ) async {
        await withTaskGroup(of: Void.self) { group in
            var inFlight = 0
            for slug in slugs {
                if inFlight >= parallelism {
                    await group.next()
                    inFlight -= 1
                }
                group.addTask { [weak fetcher] in
                    guard let fetcher else { return }
                    await fetcher.prefetchOne(slug: slug)
                }
                inFlight += 1
            }
            await group.waitForAll()
        }
    }

    /// Returns true when the slug's PNG is on disk after this call (whether
    /// pre-existing or freshly rendered). Returns false on render failure.
    @discardableResult
    private func prefetchOne(slug: String) async -> Bool {
        let lower = slug.lowercased()
        guard ServiceIconSlug.isValid(lower) else { return false }
        if isReady(slug: lower) { return true }
        if let existing = inflightTasks[lower] { return await existing.value }
        inflightSlugs = inflightSlugs.union([lower])
        let task = Task { [self] in
            let rendered = await fetchAndRender(slug: lower)
            inflightTasks[lower] = nil
            inflightSlugs = inflightSlugs.subtracting([lower])
            return rendered
        }
        inflightTasks[lower] = task
        return await task.value
    }

    private func fetchAndRender(slug lower: String) async -> Bool {
        guard let svg = await downloadSVG(slug: lower), svg.count <= Self.maxSVGBytes else {
            failedSlugs = failedSlugs.union([lower])
            return false
        }
        ServiceIconCache.writeSVG(svg, forSlug: lower)
        guard let png = await renderer(svg), !png.isEmpty else {
            failedSlugs = failedSlugs.union([lower])
            return false
        }
        ServiceIconCache.writePNG(png, forSlug: lower)
        imageCache.removeObject(forKey: lower as NSString)
        // Reassign (not mutate-in-place) so @Observable fires didSet and any
        // SwiftUI view reading isReady / cachedImage re-renders.
        failedSlugs = failedSlugs.subtracting([lower])
        readySlugs = readySlugs.union([lower])
        return true
    }

    private func downloadSVG(slug: String) async -> Data? {
        if let downloader { return await downloader(slug) }
        guard let url = URL(string: "\(cdnBase)/\(slug).svg") else { return nil }
        let request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: Self.requestTimeoutSeconds
        )
        do {
            let (bytes, response) = try await session.bytes(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return nil
            }
            guard response.expectedContentLength <= Self.maxSVGBytes else { return nil }
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count > Self.maxSVGBytes { return nil }
            }
            return data
        } catch {
            return nil
        }
    }

    /// Mark every cached PNG slug as ready on launch. Scans the cache directory
    /// so slugs persisted by a previous version (or by a community recipe)
    /// are also recognized. Drops corrupt PNGs on the way through so the
    /// warm cycle re-fetches them on the next launch. Re-runs on each
    /// instantiation so the dock has instant icons after a process restart.
    private func hydrateReadySlugs() {
        // Filename pattern: `<slug>@<size>.png`. The `stem` (filename minus
        // `.png`) ends with `@<size>`; we strip that to recover the slug.
        let sizeMarker = "@\(ServiceIconCache.renderSize)"
        guard let dir = try? AppPaths.iconCacheDirectory(),
              let entries = try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
              )
        else {
            readySlugs = []
            return
        }
        var found: Set<String> = []
        for url in entries where url.pathExtension == "png" {
            let stem = url.deletingPathExtension().lastPathComponent
            guard stem.hasSuffix(sizeMarker) else { continue }
            let slug = String(stem.dropLast(sizeMarker.count)).lowercased()
            let data = (try? Data(contentsOf: url)) ?? Data()
            if ServiceIconCache.isPNG(data) {
                found.insert(slug)
            } else {
                // Corrupt file on disk (e.g. previous run crashed mid-write,
                // CDN returned a 3-byte error body). Drop it so the warm
                // cycle re-downloads on this launch.
                try? FileManager.default.removeItem(at: url)
                imageCache.removeObject(forKey: slug as NSString)
            }
        }
        readySlugs = found
    }
}

extension ServiceIconCatalog {
    /// Account override first, then recipe `iconSlug`.
    static func simpleIconsSlug(
        for account: Account,
        catalog: RecipeCatalog = .shared
    ) -> String? {
        if let slug = account.iconSlug?.trimmingCharacters(in: .whitespacesAndNewlines),
           !slug.isEmpty
        {
            return slug.lowercased()
        }
        let recipeSlug = catalog.recipe(id: account.recipeID).iconSlug?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let recipeSlug, !recipeSlug.isEmpty else { return nil }
        return recipeSlug.lowercased()
    }
}

/// File-system helpers for the shared per-slug cache. Disk layout:
///
/// - `<cacheDir>/<slug>.svg`
/// - `<cacheDir>/<slug>@1024.png`
enum ServiceIconCache {
    /// Pixel size used for the pre-warmed PNG cache. Matches
    /// `SVGImageRenderer.defaultRenderSize`; duplication keeps cache nonisolated.
    static let renderSize: Int = 1024

    struct CachedImage {
        let url: URL
        let data: Data
    }

    static func cacheDirectory(fileManager: FileManager = .default) throws -> URL {
        try AppPaths.iconCacheDirectory(fileManager: fileManager)
    }

    static func svgURL(forSlug slug: String, fileManager: FileManager = .default) -> URL? {
        guard ServiceIconSlug.isValid(slug), let dir = try? cacheDirectory(fileManager: fileManager) else { return nil }
        return dir.appendingPathComponent("\(slug).svg", isDirectory: false)
    }

    static func pngURL(forSlug slug: String, fileManager: FileManager = .default) -> URL? {
        guard ServiceIconSlug.isValid(slug), let dir = try? cacheDirectory(fileManager: fileManager) else { return nil }
        return dir.appendingPathComponent("\(slug)@\(renderSize).png", isDirectory: false)
    }

    static func cachedSVG(forSlug slug: String, fileManager: FileManager = .default) -> CachedImage? {
        guard let url = svgURL(forSlug: slug, fileManager: fileManager),
              fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              !data.isEmpty,
              data.starts(with: Data("<svg".utf8))
        else { return nil }
        return CachedImage(url: url, data: data)
    }

    static func cachedPNG(forSlug slug: String, fileManager: FileManager = .default) -> CachedImage? {
        guard let url = pngURL(forSlug: slug, fileManager: fileManager),
              fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              !data.isEmpty,
              Self.isPNG(data)
        else { return nil }
        return CachedImage(url: url, data: data)
    }

    /// Magic-byte check — keeps a previous run's bogus file (e.g.3-byte CDN
    /// error body) from short-circuiting `prefetchOne` and leaving the slug
    /// un-rendered forever.
    static func isPNG(_ data: Data) -> Bool {
        guard data.count >= 8 else { return false }
        return data[0] == 0x89 && data[1] == 0x50
            && data[2] == 0x4E && data[3] == 0x47
            && data[4] == 0x0D && data[5] == 0x0A
            && data[6] == 0x1A && data[7] == 0x0A
    }

    static func writeSVG(_ data: Data, forSlug slug: String, fileManager: FileManager = .default) {
        guard let url = svgURL(forSlug: slug, fileManager: fileManager) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func writePNG(_ data: Data, forSlug slug: String, fileManager: FileManager = .default) {
        guard let url = pngURL(forSlug: slug, fileManager: fileManager) else { return }
        try? data.write(to: url, options: .atomic)
    }
}