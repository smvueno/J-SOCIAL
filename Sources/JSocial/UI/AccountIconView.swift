import AppKit
import SwiftUI

struct AccountIconView: View {
    let account: Account
    let size: CGFloat
    let isLoaded: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            switch account.iconSource {
            case .serviceIcon, .profilePicture, .customImage:
                if let image = customImage {
                    if account.iconSource == .serviceIcon {
                        // Cached service PNGs are black silhouettes (R=G=B=0, alpha = shape).
                        // Invert on light mode so they read as dark on light, render as-is
                        // on dark mode so they read as white on dark. The padding gives
                        // the brand mark breathing room inside the rounded slot.
                        // .interpolation(.high) smooths the 1024→36 px downscale so
                        // small dock glyphs don't show jagged edges.
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .antialiased(true)
                            .scaledToFit()
                            .padding(size * 0.06)
                            .colorInvert()
                            .colorMultiply(colorScheme == .dark ? .white : .black)
                    } else {
                        // Profile / custom — same continuous rounded rect as the editor preview.
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                            .antialiased(true)
                            .scaledToFill()
                    }
                } else {
                    servicePlaceholder
                }
            case .sfSymbol:
                Image(systemName: account.iconValue ?? ServiceIconCatalog.defaultSymbol(for: account.recipeID))
                    .font(.system(size: size * 0.42, weight: .semibold))
            case .monogram:
                Text(ServiceIconCatalog.defaultMonogram(for: account.recipeID, shortLabel: account.shortLabel))
                    .font(.system(size: size * 0.38, weight: .semibold))
            }
        }
        .frame(width: size, height: size)
        .modifier(AccountIconClipModifier(
            rounded: account.iconSource == .profilePicture || account.iconSource == .customImage,
            size: size
        ))
        .opacity(isLoaded ? 1 : 0.55)
    }

    /// Matches editor preview (`cornerRadius: 9` at 40pt ≈ 0.225 × size).
    private struct AccountIconClipModifier: ViewModifier {
        let rounded: Bool
        let size: CGFloat

        func body(content: Content) -> some View {
            if rounded {
                content.clipShape(
                    RoundedRectangle(cornerRadius: max(6, size * 0.225), style: .continuous)
                )
            } else {
                content
            }
        }
    }

    /// Service icons are shared per slug (one PNG per Simple Icons slug on
    /// disk) — no per-account file is needed. Profile/custom still read from
    /// the per-account path because they're genuinely account-specific.
    private var customImage: NSImage? {
        if account.iconSource == .serviceIcon,
           let slug = ServiceIconCatalog.simpleIconsSlug(for: account)
        {
            // Reading `isReady` registers an @Observable dependency so the
            // dock re-renders the instant the slug's PNG lands on disk.
            _ = ServiceIconFetcher.shared.isReady(slug: slug)
            return ServiceIconFetcher.shared.cachedImage(for: slug)
        }
        // updatedAt is part of the key so a newly written profile/custom file re-renders the dock.
        let key = "\(account.id.uuidString)|\(account.iconSource.rawValue)|\(account.updatedAt.timeIntervalSinceReferenceDate)" as NSString
        if let cached = Self.imageCache.object(forKey: key) {
            return cached
        }
        guard let url = try? AccountIconStore.iconFileURL(for: account.id, source: account.iconSource),
              let image = NSImage(contentsOf: url)
        else {
            return nil
        }
        Self.imageCache.setObject(image, forKey: key)
        return image
    }

    private static let imageCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 32
        return cache
    }()

    @ViewBuilder
    private var servicePlaceholder: some View {
        if account.iconSource == .serviceIcon,
           let slug = ServiceIconCatalog.simpleIconsSlug(for: account)
        {
            let failed = ServiceIconFetcher.shared.didFail(slug: slug)
            let inflight = ServiceIconFetcher.shared.isInflight(slug: slug)
                || !ServiceIconFetcher.shared.isReady(slug: slug)
            if failed {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: size * 0.38))
                    .foregroundStyle(.orange)
                    .help("Could not download Simple Icons slug “\(slug)”")
            } else if inflight {
                ProgressView()
                    .controlSize(.small)
                    .help("Downloading service icon…")
            } else {
                Image(systemName: "photo")
                    .font(.system(size: size * 0.38))
                    .foregroundStyle(.secondary)
            }
        } else {
            Image(systemName: account.iconSource == .profilePicture ? "person.crop.circle" : "photo")
                .font(.system(size: size * 0.38))
                .foregroundStyle(.secondary)
        }
    }
}
