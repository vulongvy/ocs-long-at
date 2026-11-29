import Foundation

public struct HistoryItem: Identifiable, Codable, Equatable {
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

public struct Profile: Identifiable, Codable, Equatable {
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
    public var fbLoggedIn: Bool // 🟢 true: Đã ĐN FB | 🔴 false: Chưa ĐN FB
    
    // Dedicated, completely isolated browsing history per profile
    public var history: [HistoryItem]
    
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
        fbLoggedIn: Bool = true,
        history: [HistoryItem] = []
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
    }
}
