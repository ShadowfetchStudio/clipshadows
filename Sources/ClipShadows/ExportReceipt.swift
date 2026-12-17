import AppKit
import Darwin
import Foundation

/// Local Finder shortcuts only. Never encode output locations in the project or package.
/// Opening a project must not probe an external drive or mount a remote share.
struct ExportReceipt: Codable, Equatable, Sendable {
    private struct Item: Codable, Equatable, Sendable {
        let path: String
        let device: dev_t
        let inode: ino_t
        let birth: Int
        let birthNanoseconds: Int
        let size: off_t
        let modified: Int
        let modifiedNanoseconds: Int

        init?(_ url: URL) {
            guard url.isFileURL else { return nil }
            let path = url.path(percentEncoded: false)
            var info = stat()
            guard !path.utf8.contains(0), path.hasPrefix("/"), lstat(path, &info) == 0,
                  (info.st_mode & S_IFMT) == S_IFREG else { return nil }
            self.path = path
            device = info.st_dev
            inode = info.st_ino
            birth = info.st_birthtimespec.tv_sec
            birthNanoseconds = info.st_birthtimespec.tv_nsec
            size = info.st_size
            modified = info.st_mtimespec.tv_sec
            modifiedNanoseconds = info.st_mtimespec.tv_nsec
        }

        var url: URL { URL(fileURLWithPath: path, isDirectory: false) }
    }

    let projectID: UUID
    let libraryPath: String
    private let items: [Item]
    var urls: [URL] { items.map(\.url) }

    init?(projectID: UUID, library: URL, outputs: [URL]) {
        let items = outputs.compactMap(Item.init)
        guard !items.isEmpty, items.count == outputs.count, items.count <= 3 else { return nil }
        self.projectID = projectID
        self.libraryPath = library.path(percentEncoded: false)
        self.items = items
    }

    /// Finder should never silently select an unrelated file that reused an export name.
    func unchangedFiles() -> [URL] {
        items.compactMap { item in
            guard item.path.hasPrefix("/"), !item.path.utf8.contains(0), Item(item.url) == item else { return nil }
            return item.url
        }
    }
}

@MainActor
struct ExportHistory {
    private static let key = "recentMovieExports.v1"
    private static let disabledKey = "disableMovieExportHistory"
    let defaults: UserDefaults

    var enabled: Bool { !defaults.bool(forKey: Self.disabledKey) }

    func setEnabled(_ enabled: Bool) {
        defaults.set(!enabled, forKey: Self.disabledKey)
        if !enabled { defaults.removeObject(forKey: Self.key) }
    }

    private var records: [ExportReceipt] {
        guard enabled, let data = defaults.data(forKey: Self.key), data.count <= 512 * 1024,
              let records = try? JSONDecoder().decode([ExportReceipt].self, from: data),
              records.count <= 20 else { return [] }
        return records
    }

    func latest(for id: UUID, in library: URL) -> ExportReceipt? {
        records.first { $0.projectID == id && $0.libraryPath == library.path(percentEncoded: false) }
    }

    func remember(_ receipt: ExportReceipt) {
        update(receipt, for: receipt.projectID, libraryPath: receipt.libraryPath)
    }

    func update(_ receipt: ExportReceipt?, for id: UUID, libraryPath: String) {
        guard enabled else { return }
        var recent = records.filter { $0.projectID != id || $0.libraryPath != libraryPath }
        if let receipt { recent.insert(receipt, at: 0) }
        if let data = try? JSONEncoder().encode(Array(recent.prefix(20))), data.count <= 512 * 1024 {
            defaults.set(data, forKey: Self.key)
        }
    }
}

extension EditorStore {
    func restoreExportShortcut() {
        latestReceipt = library.flatMap { exportHistory.latest(for: project.id, in: $0.directory) }
        lastExport = latestReceipt?.urls ?? []
    }

    func setRememberMovieExports(_ enabled: Bool) {
        exportHistory.setEnabled(enabled)
        rememberMovieExports = enabled
        if !enabled {
            latestReceipt = nil
            lastExport = []
        }
    }

    func rememberMovies(_ urls: [URL], for id: UUID) async {
        guard !urls.isEmpty, let directory = library?.directory else { return }
        let receipt = await Task.detached(priority: .utility) {
            ExportReceipt(projectID: id, library: directory, outputs: urls)
        }.value
        exportHistory.update(receipt, for: id, libraryPath: directory.path(percentEncoded: false))
        guard project.id == id else { return }
        latestReceipt = receipt
        lastExport = receipt?.urls ?? []
    }

    func revealLastExport() {
        guard !isExporting, !lastExport.isEmpty else { return }
        guard let receipt = latestReceipt else {
            NSWorkspace.shared.activateFileViewerSelecting(lastExport)
            return
        }
        Task {
            let available = await Task.detached(priority: .userInitiated) { receipt.unchangedFiles() }.value
            guard receipt == latestReceipt, !isExporting else { return }
            if available.count != lastExport.count {
                errorBanner = available.isEmpty
                    ? "The last export moved, changed or is unavailable. Check the drive or export again."
                    : "Some export files moved, changed or are unavailable. Finder shows the remaining files."
            }
            if !available.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(available) }
        }
    }
}
