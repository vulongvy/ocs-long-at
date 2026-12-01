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

/// The kind of account a profile was created for. Chosen FIRST in the
/// create-profile flow (v3.1); it drives the suggested name, the group,
/// the first tab's home page and which login status is shown first.
///
/// This enum lives in the Foundation-only model file, so it exposes the
/// SF Symbol name as a plain string; the SwiftUI badge colour is mapped
/// in the views (see `badgeColor` in GridView.swift).
public enum ProfileType: String, Codable, CaseIterable, Sendable {
    case facebook
    case zalo
    case youtube
    case claude
    case google
    case web

    public var displayName: String {
        switch self {
        case .facebook: return "Facebook"
        case .zalo: return "Zalo"
        case .youtube: return "YouTube"
        case .claude: return "Muse"
        case .google: return "Google/Gmail"
        case .web: return "Web chung"
        }
    }

    /// Short badge text shown on profile cards/rows.
    public var badgeText: String {
        switch self {
        case .facebook: return "FB"
        case .zalo: return "Zalo"
        case .youtube: return "YTB"
        case .claude: return "Muse"
        case .google: return "Gmail"
        case .web: return "Web"
        }
    }

    /// Prefix used for the auto-suggested profile name ("FB 1", "Zalo 1"...).
    public var namePrefix: String { badgeText }

    public var iconName: String {
        switch self {
        case .facebook: return "f.circle.fill"
        case .zalo: return "message.fill"
        case .youtube: return "play.rectangle.fill"
        case .claude: return "sparkles"
        case .google: return "envelope.fill"
        case .web: return "globe"
        }
    }

    /// Page the profile's FIRST tab opens on.
    public var homePage: String {
        switch self {
        case .facebook: return "https://www.facebook.com"
        case .zalo: return "https://chat.zalo.me"
        case .youtube: return "https://www.youtube.com"
        case .claude: return "https://muse.ai"
        case .google: return "https://www.google.com"
        case .web: return "https://www.google.com"
        }
    }

    /// Group the profile is filed under (user can still edit it by hand).
    public var groupName: String {
        switch self {
        case .facebook: return "Facebook"
        case .zalo: return "Zalo"
        case .youtube: return "YouTube"
        case .claude: return "Muse AI"
        case .google: return "Google"
        case .web: return "Web"
        }
    }

    /// Infers a type from a free-text group name. Used for profiles saved
    /// by older versions that have no stored type yet.
    public static func infer(fromGroup group: String) -> ProfileType {
        let g = group.lowercased()
        if g.contains("facebook") { return .facebook }
        if g.contains("zalo") { return .zalo }
        if g.contains("youtube") { return .youtube }
        if g.contains("Muse") { return .claude }
        if g.contains("google") || g.contains("gmail") { return .google }
        return .web
    }
}

/// One saved web page (bookmark/favourite) belonging to a profile.
/// Bookmarks are per profile, just like history and tabs.
public struct WebBookmark: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var url: String
    public var createdAt: Date

    public init(id: UUID = UUID(), title: String, url: String, createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.url = url
        self.createdAt = createdAt
    }
}

public struct Profile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var group: String
    public var iconName: String
    public var notes: String
    public var proxy: String
    /// v3.1: which proxy protocol `proxy` speaks: "http" | "https" | "socks5".
    /// If the proxy string itself starts with a scheme (http://, https://,
    /// socks5://) that scheme wins over this picker value (see ProxySupport).
    public var proxyType: String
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

    // v3.1: desktop mode — when on, the profile's web views request the
    // desktop layout (WKWebViewConfiguration.preferredContentMode = .desktop)
    // and present a macOS Safari user agent.
    public var desktopMode: Bool

    // v3.1: custom home page override. Empty = use the type's home page.
    // Used for the first tab and the browser's Home shortcut.
    public var homePageOverride: String

    /// The home page actually used for this profile.
    public var effectiveHomePage: String {
        let trimmed = homePageOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? profileType.homePage : trimmed
    }

    // v3.1: page zoom factor for this profile's web views (0.5 ... 2.0).
    public var pageZoom: Double

    // v3.1: when on, CACHE data (never cookies/localStorage) of this
    // profile is wiped every time its browser is closed.
    public var autoClearCache: Bool

    // v3.1: saved web pages (bookmarks/favourites) of this profile
    public var bookmarks: [WebBookmark]

    // v3.1: account type chosen at creation time, stored as the raw value
    // of ProfileType ("facebook", "zalo", ...). Profiles saved by older
    // versions have no stored value — the decoder infers it from `group`.
    public var type: String

    /// The profile's type as an enum (falls back to inferring from the
    /// group name if the stored raw value is missing/unknown).
    public var profileType: ProfileType {
        ProfileType(rawValue: type) ?? ProfileType.infer(fromGroup: group)
    }

    /// Deterministic positive 31-bit seed computed directly from UUID string
    /// (never uses Swift's per-process randomized hashValue).
    public var antiDetectSeed: Int {
        var hash: UInt64 = 14695981039346656037
        for byte in id.uuidString.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        let val = Int(hash & 0x7FFF_FFFF)
        return val == 0 ? 1 : val
    }

    /// Short 4-hex seed display for UI badges (e.g. "A4F2")
    public var antiDetectSeedHex: String {
        String(format: "%04X", antiDetectSeed & 0xFFFF)
    }

    /// Deterministic spoofed GPU renderer name for this profile.
    /// v3.4 CONSISTENCY FIX: the old list contained "Apple M1 GPU" — an
    /// iPad/Mac chip — inside an app whose UA claims to be an iPhone, and
    /// mixed formats ("Apple A17 Pro" without the "GPU" suffix the real
    /// WebGL UNMASKED_RENDERER strings always carry). A cross-check of
    /// UA <-> renderer <-> cores flagged those profiles instantly. The
    /// list is now iPhone-only, all in the real string format.
    public var spoofedGpuRenderer: String {
        let gpus = ["Apple A14 GPU", "Apple A15 GPU", "Apple A16 GPU", "Apple A17 Pro GPU", "Apple A18 GPU", "Apple A18 Pro GPU"]
        return gpus[antiDetectSeed % gpus.count]
    }

    /// Spoofed CPU core count.
    /// v3.4: every iPhone CPU from A14 through A18 is 6-core and Safari
    /// reports hardwareConcurrency 6 — the old {4, 6, 8} spread made 2/3
    /// of profiles report a core count no real iPhone has. Blending in
    /// beats standing out: always 6.
    public var spoofedCores: Int {
        return 6
    }

    public enum ProfileStatus: String, Codable, Sendable {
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
        proxyType: String = "http",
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
        darkModeEnabled: Bool = false,
        desktopMode: Bool = false,
        homePageOverride: String = "",
        pageZoom: Double = 1.0,
        autoClearCache: Bool = false,
        bookmarks: [WebBookmark] = [],
        type: String = ProfileType.web.rawValue
    ) {
        self.id = id
        self.name = name
        self.group = group
        self.iconName = iconName
        self.notes = notes
        self.proxy = proxy
        self.proxyType = proxyType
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
        self.desktopMode = desktopMode
        self.homePageOverride = homePageOverride
        self.pageZoom = pageZoom
        self.autoClearCache = autoClearCache
        self.bookmarks = bookmarks
        self.type = type
    }

    // Custom decoding so profiles saved by older versions (without the v3
    // fields) still load instead of failing the whole list.
    private enum CodingKeys: String, CodingKey {
        case id, name, group, iconName, notes, proxy, proxyType, userAgent, isPinned, isFavorite
        case lastVisitedUrl, createdAt, lastActiveAt, status, fbLoggedIn, history
        case tabs, activeTabId, adBlockEnabled, darkModeEnabled
        case bookmarks
        case type
        case desktopMode
        case pageZoom
        case autoClearCache
        case homePageOverride
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Profile"
        group = try c.decodeIfPresent(String.self, forKey: .group) ?? "Muse AI"
        iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "cube.fill"
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        proxy = try c.decodeIfPresent(String.self, forKey: .proxy) ?? ""
        proxyType = try c.decodeIfPresent(String.self, forKey: .proxyType) ?? "http"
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
        bookmarks = try c.decodeIfPresent([WebBookmark].self, forKey: .bookmarks) ?? []
        desktopMode = try c.decodeIfPresent(Bool.self, forKey: .desktopMode) ?? false
        pageZoom = try c.decodeIfPresent(Double.self, forKey: .pageZoom) ?? 1.0
        autoClearCache = try c.decodeIfPresent(Bool.self, forKey: .autoClearCache) ?? false
        homePageOverride = try c.decodeIfPresent(String.self, forKey: .homePageOverride) ?? ""
        // Older saves have no type: infer it from the group decoded above.
        if let storedType = try c.decodeIfPresent(String.self, forKey: .type),
           ProfileType(rawValue: storedType) != nil {
            type = storedType
        } else {
            type = ProfileType.infer(fromGroup: group).rawValue
        }
    }
}
