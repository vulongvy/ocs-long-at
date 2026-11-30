import Foundation

public struct HistoryItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var url: String
    public var visitedAt: Date

    public init(id: UUID = UUID(), title: String, url: String, visitedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.url = url
        self.visitedAt = visitedAt
    }
}

/// One browser tab belonging to a profile. All tabs of a profile share the
/// profile's WKWebsiteDataStore (same cookies/session), but each tab keeps
/// its own current URL/title and its own WKWebView instance.
public struct BrowserTab: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var url: String
    public var title: String

    public init(id: UUID = UUID(), url: String, title: String = "") {
        self.id = id
        self.url = url
        self.title = title
    }
}

public struct Profile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var group: String
    public var iconName: String
    public var notes: String
    public var proxy: String
    public var userAgent: String
    public var isPinned: Bool
    public var isFavorite: Bool
    public var lastVisitedUrl: String
    public var createdAt: Date
    public var lastActiveAt: Date?
    public var status: ProfileStatus

    /// DEPRECATED (v3): kept only so old v2 backups/UserDefaults still decode.
    /// Login state is NO LONGER read from this flag — it is computed from real
    /// cookies in the profile's data store (see ProfileManager.refreshLoginStatus).
    public var fbLoggedIn: Bool

    // Dedicated, completely isolated browsing history per profile
    public var history: [HistoryItem]

    // v3: real tabs of this profile (persisted in UserDefaults with the profile)
    public var tabs: [BrowserTab]
    public var activeTabId: UUID?

    // v3: per-profile utilities (real WebKit mechanisms, toggled per profile)
    public var adBlockEnabled: Bool
    public var darkModeEnabled: Bool

    public enum ProfileStatus: String, Codable {
        case active = "Active"
        case idle = "Idle"
        case loggedIn = "Logged In"
        case error = "Error"
    }

    public init(
        id: UUID = UUID(),
        name: String,
        group: String = "Muse AI",
        iconName: String = "cube.fill",
        notes: String = "",
        proxy: String = "",
        userAgent: String = "",
        isPinned: Bool = false,
        isFavorite: Bool = false,
        lastVisitedUrl: String = "https://muse.ai",
        createdAt: Date = Date(),
        status: ProfileStatus = .active,
        fbLoggedIn: Bool = false,
        history: [HistoryItem] = [],
        tabs: [BrowserTab] = [],
        activeTabId: UUID? = nil,
        adBlockEnabled: Bool = false,
        darkModeEnabled: Bool = false
    ) {
        self.id = id
        self.name = name
        self.group = group
        self.iconName = iconName
        self.notes = notes
        self.proxy = proxy
        self.userAgent = userAgent
        self.isPinned = isPinned
        self.isFavorite = isFavorite
        self.lastVisitedUrl = lastVisitedUrl
        self.createdAt = createdAt
        self.status = status
        self.fbLoggedIn = fbLoggedIn
        self.history = history
        self.tabs = tabs
        self.activeTabId = activeTabId
        self.adBlockEnabled = adBlockEnabled
        self.darkModeEnabled = darkModeEnabled
    }

    // Custom decoding so profiles saved by older versions (without the v3
    // fields) still load instead of failing the whole list.
    private enum CodingKeys: String, CodingKey {
        case id, name, group, iconName, notes, proxy, userAgent, isPinned, isFavorite
        case lastVisitedUrl, createdAt, lastActiveAt, status, fbLoggedIn, history
        case tabs, activeTabId, adBlockEnabled, darkModeEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Profile"
        group = try c.decodeIfPresent(String.self, forKey: .group) ?? "Muse AI"
        iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "cube.fill"
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        proxy = try c.decodeIfPresent(String.self, forKey: .proxy) ?? ""
        userAgent = try c.decodeIfPresent(String.self, forKey: .userAgent) ?? ""
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        lastVisitedUrl = try c.decodeIfPresent(String.self, forKey: .lastVisitedUrl) ?? "https://muse.ai"
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        lastActiveAt = try c.decodeIfPresent(Date.self, forKey: .lastActiveAt)
        status = try c.decodeIfPresent(ProfileStatus.self, forKey: .status) ?? .active
        fbLoggedIn = try c.decodeIfPresent(Bool.self, forKey: .fbLoggedIn) ?? false
        history = try c.decodeIfPresent([HistoryItem].self, forKey: .history) ?? []
        tabs = try c.decodeIfPresent([BrowserTab].self, forKey: .tabs) ?? []
        activeTabId = try c.decodeIfPresent(UUID.self, forKey: .activeTabId)
        adBlockEnabled = try c.decodeIfPresent(Bool.self, forKey: .adBlockEnabled) ?? false
        darkModeEnabled = try c.decodeIfPresent(Bool.self, forKey: .darkModeEnabled) ?? false
    }
}
