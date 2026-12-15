import Foundation
import Testing
@testable import ClipShadows

struct ReleaseTests {
    @Test func identityAndReleaseNotesMatch() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appending(path: "Resources/Info.plist"))
        let info = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let version = try #require(info["CFBundleShortVersionString"] as? String)
        let build = try #require(info["CFBundleVersion"] as? String)
        let notes = try String(contentsOf: root.appending(path: "CHANGELOG.md"), encoding: .utf8)
        let heading = try #require(notes.split(separator: "\n").first { $0.hasPrefix("## ") })
        #expect(heading.hasPrefix("## \(version) "))
        #expect(heading.contains("Build \(build) "))
        #expect(info["CFBundleIdentifier"] as? String == "com.shadowfetch.clipshadows")
        #expect(info["LSMinimumSystemVersion"] as? String == "15.0")
        #expect(info["NSSpeechRecognitionUsageDescription"] as? String != nil)
        #expect(info["NSMicrophoneUsageDescription"] == nil)
        let entitlements = try Data(contentsOf: root.appending(path: "Resources/ClipShadows.entitlements"))
        let permissions = try #require(PropertyListSerialization.propertyList(from: entitlements, format: nil) as? [String: Any])
        #expect(permissions["com.apple.security.get-task-allow"] == nil)
        #expect(permissions["com.apple.security.cs.disable-library-validation"] == nil)
    }
}
