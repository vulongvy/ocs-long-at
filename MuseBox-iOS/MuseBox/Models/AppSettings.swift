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
    
    public static let `default` = AppSettings(
        defaultHomePage: "https://muse.ai",
        viewMode: .grid,
        autoClearCacheOnExit: false,
        // Standard Safari-on-iOS user agent string. Browsers that present a
        // bare WKWebView UA (no "Safari" token) are frequently blocked or
        // looped by Google's sign-in pages, so every profile WITHOUT its own
        // custom UA falls back to this string (see BrowserView).
        defaultUserAgent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.7 Mobile/15E148 Safari/604.1",
        defaultGroup: "Muse AI",
        lockAppWithBiometrics: false,
        searchEngine: "google"
    )
}
