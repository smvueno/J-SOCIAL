import Foundation

/// Serial, asynchronous unread-debug.log writer with a size cap. Tests that need to read the
/// file back can call `flush()`.
final class SharedDebugLogWriter: @unchecked Sendable {
    static let shared = SharedDebugLogWriter()

    private static let maxBytes: UInt64 = 2 * 1024 * 1024
    private static let keepBytes: UInt64 = 1024 * 1024
    private static let trimCheckInterval = 500

    private let queue = DispatchQueue(label: "local.jsocial.unread-debug-log")
    private let formatter = ISO8601DateFormatter()
    private var url: URL?
    private var handle: FileHandle?
    private var writesSinceTrimCheck = 0
    private var didInitialTrimCheck = false

    func append(_ message: String) {
        let now = Date()
        queue.async {
            self.write(message, at: now)
        }
    }

    func flush() {
        queue.sync {}
    }

    private func write(_ message: String, at date: Date) {
        if handle == nil {
            guard let dir = try? AppPaths.applicationSupportDirectory() else { return }
            let fileURL = dir.appendingPathComponent("unread-debug.log", isDirectory: false)
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                FileManager.default.createFile(atPath: fileURL.path, contents: nil)
            }
            guard let opened = try? FileHandle(forUpdating: fileURL) else { return }
            url = fileURL
            handle = opened
            didInitialTrimCheck = false
        }
        guard let handle,
              let data = "\(formatter.string(from: date))\t\(message)\n".data(using: .utf8)
        else { return }

        writesSinceTrimCheck += 1
        if !didInitialTrimCheck || writesSinceTrimCheck >= Self.trimCheckInterval {
            didInitialTrimCheck = true
            writesSinceTrimCheck = 0
            trimIfNeeded(handle)
        }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
    }

    private func trimIfNeeded(_ handle: FileHandle) {
        guard let size = try? handle.seekToEnd(), size > Self.maxBytes else { return }
        do {
            try handle.seek(toOffset: size - Self.keepBytes)
            guard var tail = try handle.read(upToCount: Int(Self.keepBytes)) else { return }
            if let newline = tail.firstIndex(of: 0x0A) {
                tail = tail.suffix(from: tail.index(after: newline))
            }
            try handle.truncate(atOffset: 0)
            try handle.seek(toOffset: 0)
            try handle.write(contentsOf: tail)
        } catch {
            return
        }
    }
}
