import Foundation
import Testing
@testable import Clipsie

struct ConfigTests {
    private func decoded(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func redactRulesAcceptWordsAndObjects() throws {
        let json = #"{"redact": ["Acme", {"match": "/PROJ-\\d+/", "with": "[ticket]"}]}"#
        let config = try JSONDecoder().decode(Config.self, from: Data(json.utf8))
        #expect(config.redact.map(\.match) == ["Acme", #"/PROJ-\d+/"#])
        #expect(config.redact.map(\.with) == [nil, "[ticket]"])
    }

    @Test func missingKeysKeepTheirDefaults() throws {
        let config = try JSONDecoder().decode(Config.self, from: Data("{}".utf8))
        #expect(config.activePlugins == ["calc.js"])
        #expect(config.sequencesPrefix == ">>>")
        #expect(config.repeatCommandShortcut == "cmd+r")
        #expect(config.redact.isEmpty)
    }

    @Test func settingChecksNameAndType() throws {
        let file: [String: Any] = ["maxItems": 100, "searchMode": "exact"]
        let updated = try decoded(Config.setting("searchMode", to: "fuzzy", in: file))
        #expect(updated["searchMode"] as? String == "fuzzy")
        #expect(updated["maxItems"] as? Int == 100)
        #expect(throws: (any Error).self) { try Config.setting("maxitems", to: 5, in: file) }
        #expect(throws: DecodingError.self) { try Config.setting("maxItems", to: "lots", in: file) }
        #expect(throws: DecodingError.self) { try Config.setting("ignoredApps", to: "com.apple.Safari", in: file) }
        #expect(try decoded(Config.setting("ignoredApps", to: ["com.apple.Safari"], in: file))["ignoredApps"] as? [String] == ["com.apple.Safari"])
    }

    @Test func everySettingHasADefault() throws {
        let defaults = try Config.defaults()
        for key in ["historyHotkey", "maxItems", "searchProviders", "redact", "ignoreNextCopyHotkey", "pollInterval"] {
            #expect(defaults[key] != nil, "\(key)")
        }
    }

    @Test func commandLineArgumentsThatAreNotCommandsStartTheApp() {
        #expect(CLI.run([]) == nil)
        #expect(CLI.run(["-AppleLanguages", "(de)"]) == nil)
        #expect(CLI.run(["frobnicate"]) == 64)
        #expect(CLI.run(["config", "set", "maxItems"]) == 64)
    }
}
