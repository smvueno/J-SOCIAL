import AppKit
import SwiftUI

struct AccountEditorSheet: View {
    let title: String
    let existingAccountID: UUID?
    /// Names already used by other accounts, so a new one gets its own.
    let existingLabels: [String]
    @Binding var draft: AccountDraft
    /// Why the last Save failed, if it did.
    let saveError: String?
    let onCancel: () -> Void
    let onSave: () -> Void
    /// Optional hook called when the user switches to Profile picture — drives
    /// `__jsocialFetchProfilePicture()` on the live web view if one is loaded.
    var onProfileFetch: (() -> Void)?

    @State private var isCustomizing: Bool
    @State private var profileHint: String?
    /// Bumped when source changes so SwiftUI remounts the preview and re-reads
    /// the on-disk icon file (the fetcher just dropped a new one).
    @State private var previewTick: Int = 0
    /// Filters the bundled Simple Icons title/slug list (Service icon only).
    @State private var simpleIconsSearch: String = ""

    private let symbolColumns = [GridItem(.adaptive(minimum: 36), spacing: 8)]

    init(
        title: String,
        existingAccountID: UUID?,
        existingLabels: [String] = [],
        draft: Binding<AccountDraft>,
        saveError: String?,
        onCancel: @escaping () -> Void,
        onSave: @escaping () -> Void,
        onProfileFetch: (() -> Void)? = nil
    ) {
        self.title = title
        self.existingAccountID = existingAccountID
        self.existingLabels = existingLabels
        self._draft = draft
        self.saveError = saveError
        self.onCancel = onCancel
        self.onSave = onSave
        self.onProfileFetch = onProfileFetch
        self._isCustomizing = State(initialValue: existingAccountID != nil)
    }

    private var isAdding: Bool { existingAccountID == nil }
    private var needsWebAddress: Bool { AccountDraft.needsWebAddress(recipeID: draft.recipeID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.title3.weight(.semibold))

            Form {
                if isAdding {
                    serviceChoiceSection
                }
                if !draft.needsServiceChoice {
                    accountSection
                    customizeToggleSection
                    if isCustomizing {
                        iconSection
                        Section("How it stays ready") {
                            KeepAliveModeCards(
                                policy: $draft.keepAlivePolicy,
                                checkIntervalSeconds: $draft.checkIntervalSeconds,
                                idleCoolSeconds: $draft.idleCoolSeconds
                            )
                        }
                        notificationsSection
                    }
                }
            }
            .formStyle(.grouped)

            if let saveError {
                Label(saveError, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(isAdding ? "Add" : "Save", action: onSave)
                    .keyboardShortcut(.defaultAction)
                    .tint(BrandColor.pink)
                    .disabled(!draft.isValid)
            }
        }
        .padding(20)
        .frame(width: 480)
        .task {
            guard !draft.needsServiceChoice else { return }
            applyIconSourceChange(draft.iconSource, isInitial: true)
        }
        .task(id: draft.iconSource) {
            await watchProfileCaptureIfNeeded()
        }
    }

    private var serviceChoiceSection: some View {
        Section("Service") {
            ForEach(RecipeCatalog.shared.allRecipes) { recipe in
                ChoiceCard(
                    title: recipe.displayName,
                    detail: AccountDraft.needsWebAddress(recipeID: recipe.id) ? "Any website" : nil,
                    isSelected: !draft.needsServiceChoice && draft.recipeID == recipe.id,
                    action: { chooseService(recipe.id) }
                )
            }
        }
    }

    private var accountSection: some View {
        Section("Account") {
            if !isAdding {
                LabeledContent("Service") {
                    Text(RecipeCatalog.shared.recipe(id: draft.recipeID).displayName)
                        .foregroundStyle(.secondary)
                }
            }
            TextField("Name", text: $draft.shortLabel)
            problemHint(.missingShortLabel)
            Text("Shown under the icon and in notifications, after the service name.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
            if needsWebAddress || isCustomizing {
                webAddressField
            }
        }
    }

    private var webAddressField: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Web address", text: $draft.defaultURLString, prompt: Text("example.com"))
            problemHint(.invalidStartURL)
            problemHint(.startURLNotAllowed)
            Text("The page this account opens on.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private var customizeToggleSection: some View {
        Section {
            Button {
                isCustomizing.toggle()
            } label: {
                HStack {
                    Image(systemName: isCustomizing ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Customize")
                        Text("Web address, icon, how it stays ready, notifications and links")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isCustomizing ? "Open" : "Closed")
        }
    }

    private var iconSection: some View {
        Section("Icon") {
            Picker("Icon", selection: $draft.iconSource) {
                Text("Service logo").tag(AccountIconSource.serviceIcon)
                Text("Profile picture").tag(AccountIconSource.profilePicture)
                Text("Initials").tag(AccountIconSource.monogram)
                Text("Symbol").tag(AccountIconSource.sfSymbol)
                Text("Your own image").tag(AccountIconSource.customImage)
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
                    .help("Get the picture again")
            }

            if draft.iconSource == .serviceIcon {
                TextField("Search logos…", text: $simpleIconsSearch)
                simpleIconsPickerResults
                TextField("Logo name", text: $draft.iconSlugText)
                problemHint(.invalidIconSlug)
                Text("Pick from the list or type a logo name (for example gmail). Leave blank for the service’s own logo. Logos come from Simple Icons \(SimpleIconsIndex.pinnedMajor).")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .task(id: draft.iconSlugText) {
                        try? await Task.sleep(for: .milliseconds(500))
                        guard !Task.isCancelled else { return }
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
                                            ? BrandColor.coral.opacity(0.2)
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
                problemHint(.missingCustomImage)
                Text("Use your own PNG or JPEG. A copy is kept on this Mac.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var notificationsSection: some View {
        Section("Notifications and links") {
            Toggle("Mute notifications", isOn: $draft.isMuted)
            Text("Badge still updates. No banner or sound while muted.")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            Toggle("Open links to other websites in your web browser", isOn: $draft.openExternalLinks)
            Text("When off, they open inside J-SOCIAL.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private func chooseService(_ recipeID: String) {
        draft.chooseService(recipeID, existingLabels: existingLabels)
        applyIconSourceChange(draft.iconSource, isInitial: true)
    }

    @ViewBuilder
    private func problemHint(_ problem: AccountDraftProblem) -> some View {
        if draft.problems.contains(problem) {
            Label(problem.hint, systemImage: "exclamationmark.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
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
            Text("Type a brand name to search the logos.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        } else {
            let matches = SimpleIconsIndex.filter(query: query)
            if matches.isEmpty {
                Text("No logos match “\(query)”.")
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
                                    ? BrandColor.coral.opacity(0.15)
                                    : Color.clear)
                        }
                    }
                    if matches.count >= SimpleIconsIndex.visibleResultLimit {
                        Text("Showing the first \(SimpleIconsIndex.visibleResultLimit). Type more to narrow it down.")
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
            "The service’s logo. Downloaded when you save."
        case .profilePicture:
            "Your profile picture, taken from the account once you are logged in."
        case .monogram:
            "Two letters from the name or the service."
        case .sfSymbol:
            "A symbol built into macOS. Pick one below."
        case .customImage:
            "A picture you choose."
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
            profileHint = "Saved profile picture is ready. Click Refresh to get a newer one."
        } else {
            profileHint = "Log in to this account, then come back here. The picture is picked up automatically."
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
            profileHint = "Getting the profile picture from the account…"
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
