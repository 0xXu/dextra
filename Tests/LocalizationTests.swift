import Foundation
import Testing

struct LocalizationTests {
    /// The compiled tables of this test bundle come from the same catalog as the app and the extension.
    @Test func everyStringHasBothLanguages() throws {
        final class Token {}
        let bundle = Bundle(for: Token.self)
        func keys(_ language: String) throws -> [String: String] {
            let path = try #require(bundle.path(forResource: language, ofType: "lproj"))
            var all: [String: String] = [:]
            for file in try FileManager.default.contentsOfDirectory(atPath: path) where file.hasPrefix("Localizable.strings") {
                let table = try #require(NSDictionary(contentsOfFile: path + "/" + file) as? [String: Any])
                for (key, value) in table { all[key] = value as? String ?? "plural" }
            }
            return all
        }
        let (english, chinese) = (try keys("en"), try keys("zh-Hans"))
        #expect(english.count > 400)
        #expect(Set(english.keys) == Set(chinese.keys))
        // Template variables are matched by name, so a translation must keep them.
        let variable = /\{\{\w+\}\}/
        for (key, value) in english {
            #expect(value.firstMatch(of: /[\u{4E00}-\u{9FFF}]/) == nil, "\(key)")
            #expect(Set(value.matches(of: variable).map { String($0.output) }) == Set(key.matches(of: variable).map { String($0.output) }), "\(key)")
        }
    }

    @Test func englishFollowsNumbersAndOrder() throws {
        final class Token {}
        let path = try #require(Bundle(for: Token.self).path(forResource: "en", ofType: "lproj"))
        let english = try #require(Bundle(path: path))
        let locale = Locale(identifier: "en")
        #expect(String(localized: "\(1) 个项目", bundle: english, locale: locale) == "1 item")
        #expect(String(localized: "\(2) 个项目", bundle: english, locale: locale) == "2 items")
        #expect(String(localized: "第 \(2) 步，共 \(4) 步", bundle: english, locale: locale) == "Step 2 of 4")
    }
}
