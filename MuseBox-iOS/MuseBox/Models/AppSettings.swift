import Foundation

public struct AppSettings: Codable {
    public var defaultHomePage: String
    public var viewMode: ViewMode
    public var autoClearCacheOnExit: Bool
    public var defaultUserAgent: String
    public var defaultGroup: String
    
    public enum ViewMode: String, Codable {
        case grid = "grid" // MultiBox style (Image 1)
        case list = "list" // Go Mobile style (Image 2)
    }
    
    public static let `default` = AppSettings(
        defaultHomePage: "https://muse.ai",
        viewMode: .grid,
        autoClearCacheOnExit: false,
        defaultUserAgent: "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1",
        defaultGroup: "Muse AI"
    )
}
