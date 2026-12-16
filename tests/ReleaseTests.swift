import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct ReleaseTests {
    @Test func identityAndReleaseNotesMatch() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appending(path: "Resources/Info.plist"))
        let info = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let version = try #require(info["CFBundleShortVersionString"] as? String)
        let build = try #require(info["CFBundleVersion"] as? String)
        let notes = try String(contentsOf: root.appending(path: "CHANGELOG.md"), encoding: .utf8)
        // Changes for the next build collect under Unreleased until its version is assigned.
        let heading = try #require(notes.split(separator: "\n").first { $0.hasPrefix("## ") && $0 != "## Unreleased" })
        #expect(heading.hasPrefix("## \(version) "))
        #expect(heading.contains("Build \(build) "))
        let readme = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
        #expect(info["CFBundleExecutable"] as? String == "ClipShadows")
        #expect(readme.contains("**\(version) build \(build)**"))
        #expect(info["CFBundleIconFile"] as? String == "AppIcon")
        #expect(FileManager.default.fileExists(atPath: root.appending(path: "Resources/AppIcon.icns").path))
        #expect(info["CFBundleIdentifier"] as? String == "com.shadowfetch.clipshadows")
        #expect(info["LSMinimumSystemVersion"] as? String == "15.0")
        #expect(info["NSSpeechRecognitionUsageDescription"] as? String != nil)
        #expect(info["NSMicrophoneUsageDescription"] == nil)
        let entitlements = try Data(contentsOf: root.appending(path: "Resources/ClipShadows.entitlements"))
        let permissions = try #require(PropertyListSerialization.propertyList(from: entitlements, format: nil) as? [String: Any])
        #expect(permissions["com.apple.security.get-task-allow"] == nil)
        #expect(permissions["com.apple.security.cs.disable-library-validation"] == nil)
    }

    @Test func stagedBundlePublication() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
        process.arguments = [root.appending(path: "scripts/promote.swift").path, "--test"]
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }
}
