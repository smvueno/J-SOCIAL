import AppKit
import SwiftUI

/// Shown instead of the main window when the list of accounts cannot be opened.
struct StartupErrorView: View {
    let errorDescription: String
    let onRetry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("J-SOCIAL could not open your accounts", systemImage: "exclamationmark.triangle")
        } description: {
            Text(errorDescription)
                .textSelection(.enabled)
        } actions: {
            HStack {
                Button("Show data folder", action: showDataFolder)
                Button("Try again", action: onRetry)
                    .keyboardShortcut(.defaultAction)
                    .tint(BrandColor.pink)
            }
        }
        .frame(minWidth: 900, minHeight: 640)
    }

    private func showDataFolder() {
        let folder = AppPaths.dataFolderLocation()
        if FileManager.default.fileExists(atPath: folder.path) {
            NSWorkspace.shared.activateFileViewerSelecting([folder])
        } else {
            NSWorkspace.shared.open(folder.deletingLastPathComponent())
        }
    }
}
