import XCTest
@testable import HerdrFloatCore

/// key 是中文原文，查表失败会静默显示中文，在中文系统上看不出来，所以每种语言都要查全。
final class L10nTests: XCTestCase {
    override func tearDown() { L10n.language = "zh-Hans" }

    private func table(_ language: String) throws -> [String: String] {
        let url = try XCTUnwrap(L10n.base.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language), language)
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        return try XCTUnwrap(plist as? [String: String], language)
    }

    /// 格式串里的占位符，排好序：「%1$@」「%2$lld」「%lld」…
    private func placeholders(_ text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: #"%(\d+\$)?(@|lld)"#)
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }.sorted()
    }

    func testLanguageList() {
        XCTAssertGreaterThanOrEqual(L10n.availableLanguages.count, 34)
        for language in ["zh-Hans", "zh-Hant", "en", "ja", "de", "ar", "he"] {
            XCTAssertTrue(L10n.availableLanguages.contains(language), language)
        }
    }

    func testEveryLanguageHasSameKeysAndPlaceholders() throws {
        let base = try table("zh-Hans")
        XCTAssertFalse(base.isEmpty)
        for (key, value) in base { XCTAssertEqual(key, value, "简体中文应与 key 相同") }
        for language in L10n.availableLanguages where language != "zh-Hans" {
            let strings = try table(language)
            XCTAssertEqual(Set(strings.keys), Set(base.keys), language)
            for (key, value) in strings {
                XCTAssertFalse(value.trimmingCharacters(in: .whitespaces).isEmpty, "\(language): \(key)")
                XCTAssertEqual(placeholders(value), placeholders(key), "\(language): \(key)")
                // 占位符之外不能有落单的 %，否则 String(format:) 会读错参数
                XCTAssertEqual(value.filter { $0 == "%" }.count, placeholders(key).count, "\(language): \(key)")
                if placeholders(key).isEmpty || key.contains(where: { $0 >= "\u{4e00}" && $0 <= "\u{9fff}" }) {
                    // 繁体、日语里个别词与简体同形（如「大」「%lld秒」），不算漏译
                    if !["zh-Hant", "ja"].contains(language) { XCTAssertNotEqual(value, key, "\(language) 没翻译：\(key)") }
                }
            }
        }
    }

    func testSourceKeysAreAllInTable() throws {
        // 源码里每个 tr("…") 的 key 都得在表里，否则其它语言会露出中文
        let base = try table("zh-Hans")
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources")
        let regex = try NSRegularExpression(pattern: #"tr\("((?:[^"\\]|\\.)*)""#)
        var found = Set<String>()
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8) as NSString
            for match in regex.matches(in: text as String, range: NSRange(location: 0, length: text.length)) {
                found.insert(text.substring(with: match.range(at: 1)))
            }
        }
        XCTAssertGreaterThan(found.count, 40)
        XCTAssertEqual(found.subtracting(base.keys), [])
        XCTAssertEqual(Set(base.keys).subtracting(found), [], "表里有源码不用的 key")
    }

    func testFormatsInOtherLanguages() {
        L10n.language = "en"
        XCTAssertEqual(TaskKind.blocked.label, "Needs you")
        XCTAssertEqual(formatElapsed(192), "3m 12s")
        XCTAssertEqual(formatElapsed(3900), "1h 5m")
        XCTAssertEqual(tr("%@前", formatElapsed(59)), "59s ago")
        XCTAssertEqual(blockedReminderTitle(appName: "Claude Code"), "⚠️ Claude Code has been waiting for you for over 5 min")
        L10n.language = "de"
        XCTAssertEqual(tr("%@前", formatElapsed(192)), "vor 3 Min. 12 Sek.")
        XCTAssertEqual(tr("%1$@：%2$@", tr("要批准权限"), "wants Bash"), "Braucht Genehmigung: wants Bash")
    }
}
