import Darwin
import Foundation

/// Hidden work files that ClipShadows writes beside exports, packages and imports.
///
/// Every staging item is registered in `ClipData/Staging` with the owning process before it is
/// created and unregistered after it is committed or removed. After a crash or force quit, the
/// next launch removes items whose owner is gone. Only names that ClipShadows itself generates
/// are ever deleted, and folders the user chose are never scanned.
struct StagingLedger: Sendable {
    let directory: URL

    struct Entry: Codable, Equatable {
        var path: String
        var pid: Int32
        var started: Int64
        var created: Date
        var parentID: String? = nil // Older registrations have no directory identity.
    }

    /// A registration for one staging item. Pass it back to `finish(_:)`.
    struct Ticket: Sendable {
        let record: URL
        let item: URL
        let parentID: String?
    }

    static let prefixes = [".clipshadows-", ".package-", ".import-"]

    /// True only for `.clipshadows-<UUID>.<ext>`, `.package-<UUID>` and `.import-<UUID>[.<ext>]`.
    static func isOwnedName(_ name: String) -> Bool {
        guard let prefix = prefixes.first(where: { name.hasPrefix($0) }) else { return false }
        let rest = name.dropFirst(prefix.count)
        guard rest.count >= 36, UUID(uuidString: String(rest.prefix(36))) != nil else { return false }
        let tail = rest.dropFirst(36)
        if tail.isEmpty { return true }
        guard tail.first == ".", (2...12).contains(tail.count) else { return false }
        return tail.dropFirst().allSatisfy { $0.isLetter || $0.isNumber }
    }

    /// A process is identified by its pid and start time, so a recycled pid never keeps a stale item alive.
    static func startTime(of pid: Int32) -> Int64? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0, info.kp_proc.p_pid == pid else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        return Int64(start.tv_sec) * 1_000_000 + Int64(start.tv_usec)
    }

    static var currentStart: Int64 { startTime(of: getpid()) ?? 0 }

    /// Record an item before creating it. Registration is best effort: a read-only library
    /// must not block an export, it only loses crash cleanup for that item.
    func register(_ item: URL) -> Ticket? {
        guard Self.isOwnedName(item.lastPathComponent) else { return nil }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            guard Self.isDirectory(directory) else { return nil }
            let record = directory.appending(path: "\(UUID().uuidString).json")
            let entry = Entry(path: item.standardizedFileURL.path, pid: getpid(), started: Self.currentStart, created: .now,
                              parentID: Self.parentID(item))
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(entry).write(to: record, options: .atomic)
            return Ticket(record: record, item: item, parentID: entry.parentID)
        } catch {
            return nil
        }
    }

    /// Remove the staging item if it is still there, then the registration.
    func finish(_ ticket: Ticket?) {
        guard let ticket, Self.isDirectory(directory),
              Self.cleanup(ticket.item, expectedParent: ticket.parentID) != .retry else { return }
        _ = unlink(ticket.record.path)
    }

    /// Forget the registration but keep the item, so no later sweep removes it.
    func release(_ ticket: Ticket?) {
        guard let ticket, Self.isDirectory(directory) else { return }
        _ = unlink(ticket.record.path)
    }

    struct Sweep: Equatable {
        var removed: [URL] = []
        var kept = 0
    }

    /// Remove staging left by processes that no longer run. Also remove unregistered `.import-`
    /// items in the media folder (from version 1.0.0) once they are older than `unregisteredAge`.
    func sweep(media: URL, now: Date = .now, unregisteredAge: TimeInterval = 3_600) -> Sweep {
        let fm = FileManager.default
        var result = Sweep()
        var live = Set<String>()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // A linked or unreadable journal cannot establish which imports are safe to remove.
        let records: [URL]
        if Self.isDirectory(directory) {
            guard let entries = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
                return result
            }
            records = entries
        } else {
            var info = stat()
            guard lstat(directory.path, &info) != 0, errno == ENOENT else { return result }
            records = []
        }
        for record in records where record.pathExtension == "json" {
            guard UUID(uuidString: record.deletingPathExtension().lastPathComponent) != nil,
                  (try? fm.attributesOfItem(atPath: record.path)[.type] as? FileAttributeType) == .typeRegular,
                  let data = try? Data(contentsOf: record), let entry = try? decoder.decode(Entry.self, from: data),
                  entry.path.hasPrefix("/"), entry.pid > 0 else { continue }
            let item = URL(fileURLWithPath: entry.path)
            // Protect registered items from the legacy sweep, even if removal must be retried.
            live.insert(item.standardizedFileURL.path)
            if let start = Self.startTime(of: entry.pid) {
                if entry.started == 0 || start == entry.started {
                    result.kept += 1
                    continue
                }
            } else if kill(entry.pid, 0) == 0 || errno != ESRCH {
                // A failed process query is not proof that the owner exited.
                result.kept += 1
                continue
            }
            switch Self.cleanup(item, expectedParent: entry.parentID) {
            case .removed: result.removed.append(item)
            case .absent: break
            case .retry: result.kept += 1; continue
            }
            _ = unlink(record.path)
        }
        guard Self.isDirectory(media) else { return result }
        let candidates = (try? fm.contentsOfDirectory(at: media, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for item in candidates where item.lastPathComponent.hasPrefix(".import-") && Self.isOwnedName(item.lastPathComponent) {
            guard !live.contains(item.standardizedFileURL.path),
                  now.timeIntervalSince(Self.newestChange(item)) >= unregisteredAge else { continue }
            if Self.cleanup(item) == .removed { result.removed.append(item) }
        }
        return result
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == .typeDirectory
    }

    private static func parentID(_ item: URL) -> String? {
        var info = stat()
        guard lstat(item.deletingLastPathComponent().path, &info) == 0,
              info.st_mode & S_IFMT == S_IFDIR else { return nil }
        return "\(info.st_dev):\(info.st_ino)"
    }

    /// Even exports without a writable journal must use the same guarded cleanup.
    /// When `keep` returns true at cleanup time, the item stays and its registration is released.
    static func cleanupAction(for item: URL, ledger: Self?,
                              keep: @escaping @Sendable () -> Bool = { false }) -> @Sendable () -> Void {
        if let ledger, let ticket = ledger.register(item) {
            return { keep() ? ledger.release(ticket) : ledger.finish(ticket) }
        }
        let original = parentID(item)
        return { if !keep() { _ = cleanup(item, expectedParent: original) } }
    }

    private enum Cleanup { case absent, removed, retry }

    /// Only remove the file kind generated for this name. A missing volume or failed
    /// removal leaves its record intact, so a subsequent launch can retry cleanup.
    private static func cleanup(_ item: URL, expectedParent: String? = nil) -> Cleanup {
        let name = item.lastPathComponent
        guard isOwnedName(name) else { return .absent }
        guard let parent = parentID(item) else { return .retry }
        if let expectedParent, parent != expectedParent { return .absent }
        var info = stat()
        guard lstat(item.path, &info) == 0 else {
            return errno == ENOENT ? .absent : .retry
        }
        let kind = info.st_mode & S_IFMT
        if kind == S_IFDIR {
            guard item.pathExtension.isEmpty,
                  name.hasPrefix(".package-") || name.hasPrefix(".import-") else { return .retry }
        } else {
            guard kind == S_IFREG, !name.hasPrefix(".package-") else { return .retry }
            return unlink(item.path) == 0 ? .removed : .retry
        }
        do {
            try FileManager.default.removeItem(at: item)
            return .removed
        } catch {
            return .retry
        }
    }

    private static func newestChange(_ url: URL) -> Date {
        var newest = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantFuture
        if isDirectory(url), let children = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.contentModificationDateKey],
                                                         options: [.skipsPackageDescendants]) {
            for case let child as URL in children {
                if let date = try? child.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate {
                    newest = max(newest, date)
                }
            }
        }
        return newest
    }
}

extension ProjectLibrary {
    var staging: StagingLedger { StagingLedger(directory: directory.appending(path: "Staging", directoryHint: .isDirectory)) }
}
