import AppKit
import SwiftUI

struct AccountEditorSheet: View {
    let title: String
    let showsServicePicker: Bool
    let existingAccountID: UUID?
    @Binding var draft: AccountDraft
    let onCancel: () -> Void
    let onSave: () -> Void
    /// Optional hook called when the user switches to Profile picture — drives
    /// `__jsocialFetchProfilePicture()` on the live web view if one is loaded.
    var onProfileFetch: (() -> Void)? = nil

    @State private var profileHint: String?
    /// Bumped when source changes so SwiftUI remounts the preview and re-reads
    /// the on-disk icon file (the fetcher just dropped a new one).
    @State private var previewTick: Int = 0
    /// Filters the bundled Simple Icons title/slug list (Service icon only).
    @State private var simpleIconsSearch: String = ""

    private let symbolColumns = [GridItem(.adaptive(minimum: 36), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.title3.weight(.semibold))

            Form {
                Section("Account") {
                    if showsServicePicker {
                        Picker("Service", selection: $draft.recipeID) {
                            ForEach(RecipeCatalog.shared.allRecipes) { recipe in
                                Text(recipe.displayName).tag(recipe.id)
                            }
                        }
                        .onChange(of: draft.recipeID) { _, newID in
                            draft.applyRecipeDefaults()
                            let recipe = RecipeCatalog.shared.recipe(id: newID)
                            if draft.iconSource == .serviceIcon && recipe.iconSlug == nil {
                                draft.iconSource = .monogram
                            }
                            if draft.iconSource == .profilePicture && !recipe.profilePicture {
                                draft.iconSource = .monogram
                            }
                        }
                    } else {
                        LabeledContent("Service") {
                            Text(RecipeCatalog.shared.recipe(id: draft.recipeID).displayName)
                                .foregroundStyle(.secondary)
                        }
                    }

                    TextField("Short label", text: $draft.shortLabel)
                    Text("Shown on the dock and in notifications as Service — Short label.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    TextField("Start URL", text: $draft.defaultURLString)

                    Picker("Dock icon", selection: $draft.iconSource) {
                        Text("Service icon").tag(AccountIconSource.serviceIcon)
                        Text("Profile picture").tag(AccountIconSource.profilePicture)
                        Text("Monogram").tag(AccountIconSource.monogram)
                        Text("SF Symbol").tag(AccountIconSource.sfSymbol)
                        Text("Custom image").tag(AccountIconSource.customImage)
                    }
                    .onChange(of: draft.iconSource) { _, source in
                        // Never delete on-disk icons while editing — Save owns cleanup.
                        // Deleting here made profile previews vanish when toggling sources.
                        applyIconSourceChange(source)
                    }

                    if let profileHint {
                        Text(profileHint)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 12) {
                        draftIconPreview
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Preview")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(iconSourceDescription)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Button("Refresh", action: refreshIcon)
                            .help("Re-fetch the current source's image")
                    }

                    if draft.iconSource == .serviceIcon {
                        TextField("Search brands…", text: $simpleIconsSearch)
                        simpleIconsPickerResults
                        TextField("Simple Icons slug", text: $draft.iconSlugText)
                        Text("Pick from the list or type a slug (e.g. gmail). Leave blank for the recipe default. Index is Simple Icons \(SimpleIconsIndex.pinnedMajor).")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                            .onChange(of: draft.iconSlugText) { _, _ in
                                previewTick &+= 1
                                triggerServiceIconFetch()
                            }
                    }

                    if draft.iconSource == .sfSymbol {
                        LazyVGrid(columns: symbolColumns, spacing: 8) {
                            ForEach(ServiceIconCatalog.sfSymbolChoices, id: \.self) { symbol in
                                Button {
                                    draft.iconValue = symbol
                                } label: {
                                    Image(systemName: symbol)
                                        .font(.system(size: 16))
                                        .frame(width: 34, height: 34)
                                        .background {
                                            RoundedRectangle(cornerRadius: 8)
                                                .fill(draft.iconValue == symbol
                                                    ? Color.accentColor.opacity(0.2)
                                                    : Color.primary.opacity(0.06))
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if draft.iconSource == .customImage {
                        HStack {
                            Button("Choose Image…", action: chooseImage)
                            if draft.pendingIconFileURL != nil || draft.iconValue != nil {
                                Text(draft.pendingIconFileURL?.lastPathComponent ?? "Saved image")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Text("Use your own PNG/JPEG. Stored locally in Application Support.")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                Section("How it stays ready") {
                    KeepAliveModeCards(
                        policy: $draft.keepAlivePolicy,
                        checkIntervalSeconds: $draft.checkIntervalSeconds,
                        idleCoolSeconds: $draft.idleCoolSeconds
                    )
                }

                Section("Alerts & links") {
                    Toggle("Mute notifications", isOn: $draft.isMuted)
                    Text("Badge still updates. No banner or sound while muted.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)

                    Toggle("Open external links in default browser", isOn: $draft.openExternalLinks)
                    Text("Links outside the Start URL host (and recipe allowlist) open in Safari/Chrome.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: onSave)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.isValid)
            }
        }
        .padding(20)
        .frame(width: 480)
        .task {
            applyIconSourceChange(draft.iconSource, isInitial: true)
        }
        .task(id: draft.iconSource) {
            await watchProfileCaptureIfNeeded()
        }
    }

    @ViewBuilder
    private var draftIconPreview: some View {
        ZStack {
            if draft.iconSource == .customImage, let url = draft.pendingIconFileURL,
               let image = NSImage(contentsOf: url) {
                previewImage(image, fill: true)
            } else if let image = storedDiskPreviewImage {
                previewImage(image, fill: true)
            } else {
                AccountIconView(account: previewAccount(), size: 40, isLoaded: true)
            }
        }
        // Remount on tick + source so NSImage is re-read from disk (no stale cache).
        .id("\(previewTick)-\(draft.iconSource.rawValue)")
    }

    private func previewImage(_ image: NSImage, fill: Bool) -> some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .aspectRatio(contentMode: fill ? .fill : .fit)
            .padding(fill ? 0 : 2)
            .frame(width: 40, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    /// Profile / custom files on disk for this account (kept while switching sources).
    private var storedDiskPreviewImage: NSImage? {
        guard let id = existingAccountID else { return nil }
        switch draft.iconSource {
        case .profilePicture, .customImage:
            guard AccountIconStore.hasIcon(for: id, source: draft.iconSource),
                  let url = try? AccountIconStore.iconFileURL(for: id, source: draft.iconSource)
            else { return nil }
            return NSImage(contentsOf: url)
        case .serviceIcon, .monogram, .sfSymbol:
            return nil
        }
    }

    private func previewAccount(
        iconKind: AccountIconKind? = nil,
        iconSource: AccountIconSource? = nil,
        iconValue: String? = nil,
        iconSlug: String? = nil
    ) -> Account {
        let resolvedSource = iconSource ?? draft.iconSource
        let resolvedSlug: String?
        if let iconSlug {
            resolvedSlug = iconSlug
        } else if resolvedSource == .serviceIcon {
            resolvedSlug = draft.resolvedIconSlug()
        } else {
            resolvedSlug = nil
        }
        return Account(
            id: existingAccountID ?? UUID(),
            recipeID: draft.recipeID,
            shortLabel: draft.trimmedShortLabel.isEmpty ? "Label" : draft.trimmedShortLabel,
            defaultURL: draft.validatedURL()
                ?? RecipeCatalog.shared.recipe(id: draft.recipeID).startURL,
            iconKind: iconKind ?? draft.iconKind,
            iconValue: iconValue ?? draft.resolvedIconValue(),
            iconSource: resolvedSource,
            iconSlug: resolvedSlug
        )
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .gif, .webP]
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            draft.pendingIconFileURL = url
            draft.iconSource = .customImage
            draft.iconKind = .customImage
            draft.iconValue = "custom"
            previewTick &+= 1
        }
    }

    @ViewBuilder
    private var simpleIconsPickerResults: some View {
        let query = simpleIconsSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            Text("Type to search Simple Icons by brand name or slug.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        } else {
            let matches = SimpleIconsIndex.filter(query: query)
            if matches.isEmpty {
                Text("No matches for “\(query)”.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(matches) { entry in
                        Button {
                            draft.iconSlugText = entry.slug
                            simpleIconsSearch = entry.title
                        } label: {
                            HStack(spacing: 8) {
                                Text(entry.title)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Text(entry.slug)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 3)
                        .padding(.horizontal, 4)
                        .background {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(draft.trimmedIconSlug == entry.slug
                                    ? Color.accentColor.opacity(0.15)
                                    : Color.clear)
                        }
                    }
                    if matches.count >= SimpleIconsIndex.visibleResultLimit {
                        Text("Showing first \(SimpleIconsIndex.visibleResultLimit) — refine search for more.")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 2)
                    }
                }
            }
        }
    }

    private var iconSourceDescription: String {
        switch draft.iconSource {
        case .serviceIcon:
            "Service icon — Simple Icons CDN slug (editable below). Auto-downloads on save/refresh."
        case .profilePicture:
            "Profile picture — highest practical resolution from the logged-in session."
        case .monogram:
            "Monogram — two letters derived from the short label or service name."
        case .sfSymbol:
            "SF Symbol — built-in macOS glyph, free for Apple-platform apps."
        case .customImage:
            "Custom image — PNG/JPEG you choose, stored in Application Support."
        }
    }

    private func applyIconSourceChange(_ source: AccountIconSource, isInitial: Bool = false) {
        switch source {
        case .serviceIcon:
            draft.iconKind = .customImage
            draft.iconValue = "service"
            draft.pendingIconFileURL = nil
            profileHint = nil
            previewTick &+= 1
            triggerServiceIconFetch()
        case .profilePicture:
            draft.iconKind = .customImage
            draft.iconValue = "profile"
            draft.pendingIconFileURL = nil
            updateProfileHint()
            previewTick &+= 1
            if !isInitial || !hasStoredProfile {
                onProfileFetch?()
            }
        case .monogram:
            draft.iconKind = .monogram
            draft.iconValue = nil
            draft.pendingIconFileURL = nil
            profileHint = nil
            previewTick &+= 1
        case .sfSymbol:
            draft.iconKind = .sfSymbol
            if !isInitial {
                draft.iconValue = ServiceIconCatalog.defaultSymbol(for: draft.recipeID)
            }
            draft.pendingIconFileURL = nil
            profileHint = nil
            previewTick &+= 1
        case .customImage:
            draft.iconKind = .customImage
            draft.iconValue = "custom"
            profileHint = nil
            previewTick &+= 1
        }
    }

    private var hasStoredProfile: Bool {
        guard let id = existingAccountID else { return false }
        return AccountIconStore.hasIcon(for: id, source: .profilePicture)
    }

    private func updateProfileHint() {
        if hasStoredProfile {
            profileHint = "Saved profile picture is ready. Refresh to capture a new one from the live page."
        } else {
            profileHint = "Log in to this service, then come back here. We'll capture your avatar automatically once it's reachable."
        }
    }

    private func refreshIcon() {
        switch draft.iconSource {
        case .serviceIcon:
            guard let slug = draft.resolvedIconSlug() else { return }
            Task { @MainActor in
                await ServiceIconFetcher.shared.refetch(slug: slug)
                previewTick &+= 1
            }
        case .profilePicture:
            profileHint = "Capturing profile picture from the live page…"
            onProfileFetch?()
            Task { @MainActor in
                await watchProfileCaptureIfNeeded(expectChange: true)
            }
        default:
            break
        }
    }

    /// Poll until a profile file appears or its mtime changes (bridge capture).
    /// Does not bump `previewTick` unless the file actually changes — avoids a task loop.
    private func watchProfileCaptureIfNeeded(expectChange: Bool = false) async {
        guard draft.iconSource == .profilePicture, let id = existingAccountID else { return }
        let url = try? AccountIconStore.iconFileURL(for: id, source: .profilePicture)
        var lastMod = modificationDate(of: url)
        if lastMod != nil, !expectChange {
            updateProfileHint()
            return
        }
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(400))
            guard draft.iconSource == .profilePicture else { return }
            let now = modificationDate(of: url)
            if now != lastMod {
                lastMod = now
                previewTick &+= 1
                updateProfileHint()
                if now != nil { return }
            }
        }
    }

    private func modificationDate(of url: URL?) -> Date? {
        guard let url,
              FileManager.default.fileExists(atPath: url.path),
              let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        else { return nil }
        return values.contentModificationDate
    }

    private func triggerServiceIconFetch() {
        guard draft.iconSource == .serviceIcon, let slug = draft.resolvedIconSlug() else { return }
        Task { @MainActor in
            _ = await ServiceIconFetcher.shared.fetchIcon(for: previewAccount(iconSlug: slug))
            previewTick &+= 1
        }
    }
}
