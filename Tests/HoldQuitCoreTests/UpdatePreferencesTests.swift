import Foundation
import Testing

@Suite struct UpdatePreferencesTests {
    @Test func firstLaunchAsksAboutChecksAndKeepsDownloadsManual() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appending(path: "Resources/Info.plist"))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        let info = try #require(plist as? [String: Any])

        // Even a false default suppresses the prompt that AppUpdates waits for.
        #expect(info["SUEnableAutomaticChecks"] == nil)
        #expect(info["SUPromptUserOnFirstLaunch"] as? Bool == true)
        #expect(info["SUAllowsAutomaticUpdates"] as? Bool == false)
    }
}
