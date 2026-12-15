import Foundation

enum ProjectLocation {
    /// Honor existing development libraries without embedding the developer's disk layout.
    static func root(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        bundle: URL = Bundle.main.bundleURL,
        support: URL = URL.applicationSupportDirectory
    ) -> URL {
        if let custom = environment["CLIPSHADOWS_ROOT"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true).standardizedFileURL
        }
        let parent = bundle.deletingLastPathComponent()
        if parent.lastPathComponent == "dist" {
            let candidate = parent.deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: candidate.appending(path: "ClipData/project.json").path) {
                return candidate
            }
        }
        return support.appending(path: "ClipShadows", directoryHint: .isDirectory)
    }

    static func mediaURL(_ filename: String, in directory: URL) -> URL? {
        guard !filename.isEmpty, filename != ".", filename != "..",
              !filename.contains("/"), !filename.contains("\0") else { return nil }
        let url = directory.appendingPathComponent(filename)
        guard url.resolvingSymlinksInPath().deletingLastPathComponent().standardizedFileURL.path
                == directory.resolvingSymlinksInPath().standardizedFileURL.path else { return nil }
        return url
    }

    static func filename(_ title: String) -> String {
        let separators = CharacterSet(charactersIn: "/:\\").union(.controlCharacters)
        var name = title.components(separatedBy: separators).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        while name.utf8.count > 160 { name.removeLast() }
        return name.isEmpty ? "Untitled" : name
    }
}
