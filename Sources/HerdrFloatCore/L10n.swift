import Foundation

/// 界面文案的多语言查表。全 App 只有一张表：Core 的 `Resources/<语言>.lproj/Localizable.strings`，key 是中文原文。
/// 打包后的 App 读主 bundle（`install.sh` 把各 .lproj 拷进 `Contents/Resources`，系统设置里才能按 App 指定语言）；
/// `swift build` / `swift test` 直接跑时主 bundle 里没有，读 SwiftPM 的资源 bundle。
public enum L10n {
    private static let lock = NSLock()
    private static var forced: String?
    private static var forcedBundle: Bundle?

    /// 显式指定语言（如 "zh-Hans"），nil 为跟随系统。测试用它固定语言，不靠本机系统语言。
    public static var language: String? {
        get { lock.withLock { forced } }
        set {
            lock.withLock {
                forced = newValue
                forcedBundle = newValue
                    .flatMap { base.path(forResource: $0, ofType: "lproj") }
                    .flatMap(Bundle.init(path:))
            }
        }
    }

    /// 放着各 .lproj 的 bundle
    public static let base: Bundle =
        Bundle.main.url(forResource: "Localizable", withExtension: "strings") != nil ? .main : .module

    /// 表里有哪些语言
    public static var availableLanguages: [String] {
        base.localizations.filter { $0 != "Base" }.sorted()
    }

    static func lookup(_ key: String) -> String {
        let bundle = lock.withLock { forcedBundle } ?? base
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}

/// 取当前语言的文案。带参数时 key 是格式串，用位置参数（`%1$@`、`%2$lld`），语序由各语言自己定；整数传 Int。
public func tr(_ key: String, _ args: CVarArg...) -> String {
    let text = L10n.lookup(key)
    return args.isEmpty ? text : String(format: text, arguments: args)
}
