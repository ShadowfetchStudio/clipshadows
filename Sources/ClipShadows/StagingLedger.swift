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
    }

    /// A registration for one staging item. Pass it back to `finish(_:)`.
    struct Ticket: Sendable {
        let record: URL
        let item: URL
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
            let record = directory.appending(path: "\(UUID().uuidString).json")
            let entry = Entry(path: item.standardizedFileURL.path, pid: getpid(), started: Self.currentStart, created: .now)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(entry).write(to: record, options: .atomic)
            return Ticket(record: record, item: item)
        } catch {
            return nil
        }
    }

    /// Remove the staging item if it is still there, then the registration.
    func finish(_ ticket: Ticket?) {
        guard let ticket else { return }
        try? FileManager.default.removeItem(at: ticket.item)
        try? FileManager.default.removeItem(at: ticket.record)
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
        let records = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for record in records where record.pathExtension == "json" {
            guard let data = try? Data(contentsOf: record), let entry = try? decoder.decode(Entry.self, from: data) else {
                // An unreadable record carries no path, so there is nothing safe to delete except itself.
                try? fm.removeItem(at: record)
                continue
            }
            if Self.startTime(of: entry.pid) == entry.started {
                live.insert(entry.path)
                result.kept += 1
                continue
            }
            let item = URL(fileURLWithPath: entry.path)
            if Self.isOwnedName(item.lastPathComponent), Self.exists(item) {
                if (try? fm.removeItem(at: item)) != nil { result.removed.append(item) }
            }
            try? fm.removeItem(at: record)
        }
        let candidates = (try? fm.contentsOfDirectory(at: media, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for item in candidates where item.lastPathComponent.hasPrefix(".import-") && Self.isOwnedName(item.lastPathComponent) {
            guard !live.contains(item.standardizedFileURL.path),
                  now.timeIntervalSince(Self.newestChange(item)) >= unregisteredAge else { continue }
            if (try? fm.removeItem(at: item)) != nil { result.removed.append(item) }
        }
        return result
    }

    /// Never follow a link: a symbolic link named like staging is removed as a link only.
    private static func exists(_ url: URL) -> Bool {
        (try? url.checkResourceIsReachable()) == true
            || (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil
    }

    private static func newestChange(_ url: URL) -> Date {
        var newest = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        if let children = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.contentModificationDateKey],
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
