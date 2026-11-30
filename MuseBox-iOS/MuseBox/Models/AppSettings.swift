import Foundation

public struct AppSettings: Codable {
    public var defaultHomePage: String
    public var viewMode: ViewMode
    public var autoClearCacheOnExit: Bool
    public var defaultUserAgent: String
    public var defaultGroup: String
    /// v3.1: when true, the app requires device-owner authentication
    /// (Face ID / Touch ID / device passcode via LocalAuthentication)
    /// on launch and whenever it returns from the background.
    public var lockAppWithBiometrics: Bool
    /// v3.1: default search engine for omnibox queries that are not URLs:
    /// "google" | "duckduckgo" | "bing".
    public var searchEngine: String
    /// Local dev server IP (e.g. "192.168.1.15:3000") for OTA live update without rebuild
    public var localServerIP: String
    public var useLiveServerMode: Bool

    /// Builds the search URL for a free-text omnibox query.
    public func searchUrl(for query: String) -> String {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        switch searchEngine {
        case "duckduckgo": return "https://duckduckgo.com/?q=\(encoded)"
        case "bing": return "https://www.bing.com/search?q=\(encoded)"
        default: return "https://www.google.com/search?q=\(encoded)"
        }
    }

    /// macOS Safari user agent used by profiles with desktop mode on.
    public static let desktopUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.7 Safari/605.1.15"
    
    public enum ViewMode: String, Codable {
        case grid = "grid" // MultiBox style (Image 1)
        case list = "list" // Go Mobile style (Image 2)
    }

    public init(
        defaultHomePage: String = "https://muse.ai",
        viewMode: ViewMode = .grid,
        autoClearCacheOnExit: Bool = false,
        defaultUserAgent: String = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.7 Mobile/15E148 Safari/604.1",
        defaultGroup: String = "Muse AI",
        lockAppWithBiometrics: Bool = false,
        searchEngine: String = "google",
        localServerIP: String = "",
        useLiveServerMode: Bool = false
    ) {
        self.defaultHomePage = defaultHomePage
        self.viewMode = viewMode
        self.autoClearCacheOnExit = autoClearCacheOnExit
        self.defaultUserAgent = defaultUserAgent
        self.defaultGroup = defaultGroup
        self.lockAppWithBiometrics = lockAppWithBiometrics
        self.searchEngine = searchEngine
        self.localServerIP = localServerIP
        self.useLiveServerMode = useLiveServerMode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultHomePage = try c.decodeIfPresent(String.self, forKey: .defaultHomePage) ?? "https://muse.ai"
        viewMode = try c.decodeIfPresent(ViewMode.self, forKey: .viewMode) ?? .grid
        autoClearCacheOnExit = try c.decodeIfPresent(Bool.self, forKey: .autoClearCacheOnExit) ?? false
        defaultUserAgent = try c.decodeIfPresent(String.self, forKey: .defaultUserAgent) ?? "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.7 Mobile/15E148 Safari/604.1"
        defaultGroup = try c.decodeIfPresent(String.self, forKey: .defaultGroup) ?? "Muse AI"
        lockAppWithBiometrics = try c.decodeIfPresent(Bool.self, forKey: .lockAppWithBiometrics) ?? false
        searchEngine = try c.decodeIfPresent(String.self, forKey: .searchEngine) ?? "google"
        localServerIP = try c.decodeIfPresent(String.self, forKey: .localServerIP) ?? ""
        useLiveServerMode = try c.decodeIfPresent(Bool.self, forKey: .useLiveServerMode) ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case defaultHomePage, viewMode, autoClearCacheOnExit, defaultUserAgent
        case defaultGroup, lockAppWithBiometrics, searchEngine, localServerIP, useLiveServerMode
    }
    
    public static let `default` = AppSettings()
}
