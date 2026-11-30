import Foundation
import WebKit
import SwiftUI
import Combine
import Network

// MARK: - Proxy parsing + ProxyConfiguration (iOS 17+)

/// Parses the free-text proxy stored on a profile and builds a real
/// Network.framework ProxyConfiguration for it.
///
/// Supported text formats (same field the old UI already used):
///   "host:port"
///   "user:pass@host:port"
public enum ProxySupport {
    public struct ParsedProxy {
        public var host: String
        public var port: Int
        public var username: String?
        public var password: String?
    }

    public static func parse(_ raw: String) -> ParsedProxy? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }

        var hostPort = trimmed
        var username: String? = nil
        var password: String? = nil

        if let atIndex = trimmed.lastIndex(of: "@") {
            let userInfo = String(trimmed[..<atIndex])
            hostPort = String(trimmed[trimmed.index(after: atIndex)...])
            if let colonIndex = userInfo.firstIndex(of: ":") {
                username = String(userInfo[..<colonIndex])
                password = String(userInfo[userInfo.index(after: colonIndex)...])
            } else {
                username = userInfo
            }
        }

        guard let colonIndex = hostPort.lastIndex(of: ":") else { return nil }
        let host = String(hostPort[..<colonIndex]).trimmingCharacters(in: .whitespaces)
        let portString = String(hostPort[hostPort.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty, let port = Int(portString), port > 0, port <= 65535 else { return nil }

        return ParsedProxy(host: host, port: port, username: username, password: password)
    }

    /// Builds the [ProxyConfiguration] to assign to a WKWebsiteDataStore or a
    /// URLSessionConfiguration. Empty array = no proxy (direct connection).
    ///
    /// NOTE (WebKit behaviour): proxyConfigurations is only picked up by web
    /// content processes created AFTER it is set. Changing a profile's proxy
    /// therefore requires recreating its WKWebView — BrowserView keys its
    /// web views by the proxy string so an edit forces a fresh web view.
    @available(iOS 17.0, *)
    public static func proxyConfigurations(from raw: String) -> [ProxyConfiguration] {
        guard let parsed = parse(raw),
              let port = NWEndpoint.Port(rawValue: UInt16(parsed.port)) else { return [] }

        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(parsed.host), port: port)
        var config = ProxyConfiguration(httpCONNECTProxy: endpoint, tlsOptions: nil)
        if let username = parsed.username, let password = parsed.password {
            config.applyCredential(username: username, password: password)
        }
        // If the proxy is down we want a loud failure, NOT a silent direct
        // connection that leaks the real IP while the UI claims a proxy.
        config.allowFailover = false
        return [config]
    }
}

// MARK: - Real login status (computed from cookies, never a manual toggle)

public struct LoginStatus: Equatable {
    public var facebook: Bool = false
    public var google: Bool = false
    /// Heuristic only: true when a cookie whose name contains "session"
    /// exists on claude.ai / muse.ai in this profile's store. Cookie names
    /// on those services are not a public contract, so this can be wrong —
    /// facebook (c_user) and google (SID/SAPISID) are the reliable signals.
    public var claude: Bool = false
    public var checkedAt: Date? = nil
}

@MainActor
public class ProfileManager: ObservableObject {
    @Published public var profiles: [Profile] = []
    @Published public var selectedProfile: Profile? = nil
    @Published public var settings: AppSettings = .default
    @Published public var searchText: String = ""
    @Published public var selectedFilterTab: FilterTab = .all
    @Published public var selectedGroup: String? = nil
    @Published public var loginStatuses: [UUID: LoginStatus] = [:]

    public enum FilterTab: String, CaseIterable {
        case all = "Tất cả"
        case favorites = "Thích"
        case pinned = "Ghim"
    }

    private let saveKey = "ocs_long_at_profiles_v3"
    private let settingsKey = "ocs_long_at_settings_v2"
    
    // Cache for iOS 16 fallback stores
    private var fallbackStores: [UUID: WKWebsiteDataStore] = [:]

    public init() {
        loadSettings()
        loadProfiles()
        // v3: NO seeded/sample profiles. A fresh install starts with an
        // empty list and the UI shows a "create your first profile" state.
    }

    // MARK: - Data Store Isolation (iOS 17+ with iOS 16 fallback)

    /// Returns the profile's OWN data store and applies the
    /// profile's proxy to it on iOS 17+. On iOS 16, creates an isolated
    /// non-persistent store with cookie persistence.
    public func websiteDataStore(for profile: Profile) -> WKWebsiteDataStore {
        if #available(iOS 17.0, *) {
            let store = WKWebsiteDataStore(forIdentifier: profile.id)
            store.proxyConfigurations = ProxySupport.proxyConfigurations(from: profile.proxy)
            return store
        } else {
            if let existing = fallbackStores[profile.id] {
                return existing
            }
            let store = WKWebsiteDataStore.nonPersistent()
            fallbackStores[profile.id] = store
            restoreCookies(for: profile, into: store)
            return store
        }
    }

    public func clearData(for profile: Profile) async {
        if #available(iOS 17.0, *) {
            do {
                try await WKWebsiteDataStore.remove(forIdentifier: profile.id)
            } catch {
                print("Error clearing data store for \(profile.id): \(error.localizedDescription)")
            }
        } else {
            fallbackStores.removeValue(forKey: profile.id)
            UserDefaults.standard.removeObject(forKey: "saved_cookies_\(profile.id.uuidString)")
        }

        // Also clear browsing history for this profile
        clearHistory(for: profile.id)
    }

    // Cookie persistence for iOS 16
    private func restoreCookies(for profile: Profile, into store: WKWebsiteDataStore) {
        guard let data = UserDefaults.standard.data(forKey: "saved_cookies_\(profile.id.uuidString)"),
              let cookieDicts = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return
        }
        for dict in cookieDicts {
            var properties: [HTTPCookiePropertyKey: Any] = [:]
            for (key, val) in dict {
                properties[HTTPCookiePropertyKey(rawValue: key)] = val
            }
            if let cookie = HTTPCookie(properties: properties) {
                store.httpCookieStore.setCookie(cookie)
            }
        }
    }

    private func saveCookies(for profileId: UUID, from store: WKWebsiteDataStore) {
        store.httpCookieStore.getAllCookies { cookies in
            let cookieDicts: [[String: Any]] = cookies.compactMap { cookie in
                var dict: [String: Any] = [:]
                dict[HTTPCookiePropertyKey.name.rawValue] = cookie.name
                dict[HTTPCookiePropertyKey.value.rawValue] = cookie.value
                dict[HTTPCookiePropertyKey.domain.rawValue] = cookie.domain
                dict[HTTPCookiePropertyKey.path.rawValue] = cookie.path
                dict[HTTPCookiePropertyKey.version.rawValue] = cookie.version
                if let expiresDate = cookie.expiresDate {
                    dict[HTTPCookiePropertyKey.expires.rawValue] = expiresDate
                }
                dict[HTTPCookiePropertyKey.secure.rawValue] = cookie.isSecure
                return dict
            }
            if let data = try? JSONSerialization.data(withJSONObject: cookieDicts) {
                UserDefaults.standard.set(data, forKey: "saved_cookies_\(profileId.uuidString)")
            }
        }
    }

    // MARK: - Real login status from cookies

    public func refreshLoginStatus(for profile: Profile) {
        let store = websiteDataStore(for: profile)
        store.httpCookieStore.getAllCookies { [weak self] cookies in
            var status = LoginStatus()
            status.checkedAt = Date()
            for cookie in cookies {
                let domain = cookie.domain.lowercased()
                if domain.contains("facebook.com") && cookie.name == "c_user" {
                    status.facebook = true
                }
                if domain.contains("google.") && (cookie.name == "SID" || cookie.name == "SAPISID") {
                    status.google = true
                }
                if (domain.contains("claude.ai") || domain.contains("muse.ai"))
                    && cookie.name.lowercased().contains("session") {
                    status.claude = true
                }
            }
            Task { @MainActor in
                self?.loginStatuses[profile.id] = status
                if #available(iOS 17.0, *) {
                    // Handled natively by persistent store
                } else {
                    self?.saveCookies(for: profile.id, from: store)
                }
            }
        }
    }

    public func refreshAllLoginStatuses() {
        for profile in profiles {
            refreshLoginStatus(for: profile)
        }
    }

    // MARK: - Proxy check (proof, not promises)

    /// Fetches https://api.ipify.org through a URLSession configured with the
    /// SAME proxyConfigurations the profile's web views use, and reports the
    /// exit IP. A profile without a proxy reports the device's direct IP.
    public func testProxy(for profile: Profile, completion: @escaping (Result<String, Error>) -> Void) {
        if #available(iOS 17.0, *) {
            let config = URLSessionConfiguration.ephemeral
            config.proxyConfigurations = ProxySupport.proxyConfigurations(from: profile.proxy)
            config.timeoutIntervalForRequest = 15
            let session = URLSession(configuration: config)
            guard let url = URL(string: "https://api.ipify.org") else { return }
            session.dataTask(with: url) { data, _, error in
                if let error = error {
                    DispatchQueue.main.async { completion(.failure(error)) }
                    return
                }
                let ip = data.flatMap { String(data: $0, encoding: .utf8) }?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                DispatchQueue.main.async {
                    if ip.isEmpty {
                        completion(.failure(NSError(domain: "ProxyTest", code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "Không nhận được IP trả về"])))
                    } else {
                        completion(.success(ip))
                    }
                }
            }.resume()
        } else {
            let session = URLSession(configuration: .ephemeral)
            guard let url = URL(string: "https://api.ipify.org") else { return }
            session.dataTask(with: url) { data, _, error in
                if let error = error {
                    DispatchQueue.main.async { completion(.failure(error)) }
                    return
                }
                let ip = data.flatMap { String(data: $0, encoding: .utf8) }?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                DispatchQueue.main.async {
                    let note = profile.proxy.isEmpty ? ip : "\(ip) (Proxy native yêu cầu iOS 17+)"
                    completion(.success(note))
                }
            }.resume()
        }
    }

    // MARK: - Tabs (per profile, persisted with the profile)

    /// Guarantees the profile has at least one tab; returns the active tab.
    @discardableResult
    public func ensureTabs(for profile: Profile) -> BrowserTab {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else {
            return BrowserTab(url: profile.lastVisitedUrl)
        }
        if profiles[index].tabs.isEmpty {
            let tab = BrowserTab(url: profiles[index].lastVisitedUrl)
            profiles[index].tabs = [tab]
            profiles[index].activeTabId = tab.id
            saveProfiles()
        }
        if let activeId = profiles[index].activeTabId,
           let active = profiles[index].tabs.first(where: { $0.id == activeId }) {
            return active
        }
        let first = profiles[index].tabs[0]
        profiles[index].activeTabId = first.id
        saveProfiles()
        return first
    }

    public func addTab(to profileId: UUID, url: String = "https://muse.ai") -> BrowserTab {
        let tab = BrowserTab(url: url)
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return tab }
        profiles[index].tabs.append(tab)
        profiles[index].activeTabId = tab.id
        saveProfiles()
        return tab
    }

    public func closeTab(profileId: UUID, tabId: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        profiles[index].tabs.removeAll(where: { $0.id == tabId })
        if profiles[index].tabs.isEmpty {
            // A profile always keeps at least one tab.
            let tab = BrowserTab(url: profiles[index].lastVisitedUrl)
            profiles[index].tabs = [tab]
            profiles[index].activeTabId = tab.id
        } else if profiles[index].activeTabId == tabId {
            profiles[index].activeTabId = profiles[index].tabs.last?.id
        }
        saveProfiles()
    }

    public func setActiveTab(profileId: UUID, tabId: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        profiles[index].activeTabId = tabId
        saveProfiles()
    }

    public func updateTab(profileId: UUID, tabId: UUID, url: String, title: String) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }),
              let tabIndex = profiles[index].tabs.firstIndex(where: { $0.id == tabId }) else { return }
        if profiles[index].tabs[tabIndex].url == url && profiles[index].tabs[tabIndex].title == title { return }
        profiles[index].tabs[tabIndex].url = url
        if !title.isEmpty { profiles[index].tabs[tabIndex].title = title }
        profiles[index].lastVisitedUrl = url
        profiles[index].lastActiveAt = Date()
        saveProfiles()
    }

    // MARK: - Dedicated Local History per Profile

    public func logHistory(profileId: UUID, url: String, title: String) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }

        // Avoid flooding history with consecutive duplicates of the same URL
        if profiles[index].history.first?.url == url { return }

        let item = HistoryItem(title: title.isEmpty ? url : title, url: url, visitedAt: Date())
        profiles[index].history.insert(item, at: 0)

        // Keep up to 100 history items per profile
        if profiles[index].history.count > 100 {
            profiles[index].history.removeLast()
        }

        profiles[index].lastVisitedUrl = url
        profiles[index].lastActiveAt = Date()
        saveProfiles()
    }

    public func clearHistory(for profileId: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        profiles[index].history.removeAll()
        saveProfiles()
    }

    // MARK: - Profile Management

    public func addProfile(
        name: String,
        group: String = "Muse AI",
        proxy: String = "",
        notes: String = ""
    ) {
        let newProfile = Profile(
            name: name.isEmpty ? "Muse \(profiles.count + 1)" : name,
            group: group.isEmpty ? "Muse AI" : group,
            notes: notes,
            proxy: proxy,
            status: .active
        )
        profiles.append(newProfile)
        saveProfiles()
    }

    public func batchCreateProfiles(prefix: String = "Muse", count: Int = 10, group: String = "Muse AI") {
        let startIndex = profiles.count + 1
        for i in 0..<count {
            let name = "\(prefix) \(startIndex + i)"
            let profile = Profile(
                name: name,
                group: group,
                status: .active
            )
            profiles.append(profile)
        }
        saveProfiles()
    }

    public func updateProfile(_ profile: Profile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
            saveProfiles()
        }
    }

    public func deleteProfile(_ profile: Profile) {
        Task {
            await clearData(for: profile)
        }
        profiles.removeAll(where: { $0.id == profile.id })
        loginStatuses.removeValue(forKey: profile.id)
        saveProfiles()
    }

    // MARK: - Backup & Restore

    public func exportBackup() -> URL? {
        return BackupManager.shared.exportBackup(profiles: profiles)
    }

    public func restoreBackup(from fileURL: URL) -> Bool {
        do {
            let restored = try BackupManager.shared.restoreBackup(from: fileURL)
            self.profiles = restored
            saveProfiles()
            return true
        } catch {
            print("Failed to restore: \(error)")
            return false
        }
    }

    // MARK: - Helpers & Stats

    public func countForGroup(_ group: String) -> Int {
        profiles.filter { $0.group == group }.count
    }

    public var activeCount: Int {
        profiles.filter { $0.status == .active || $0.status == .loggedIn }.count
    }

    public var filteredProfiles: [Profile] {
        var result = profiles
        switch selectedFilterTab {
        case .all: break
        case .favorites: result = result.filter { $0.isFavorite }
        case .pinned: result = result.filter { $0.isPinned }
        }

        if let group = selectedGroup {
            result = result.filter { $0.group == group }
        }

        if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            let query = searchText.lowercased()
            result = result.filter {
                $0.name.lowercased().contains(query) ||
                $0.group.lowercased().contains(query) ||
                $0.proxy.lowercased().contains(query)
            }
        }
        return result
    }

    // MARK: - Local Persistence

    private func saveProfiles() {
        do {
            let data = try JSONEncoder().encode(profiles)
            UserDefaults.standard.set(data, forKey: saveKey)
        } catch {
            print("Failed to encode profiles: \(error)")
        }
    }

    private func loadProfiles() {
        guard let data = UserDefaults.standard.data(forKey: saveKey) else { return }
        do {
            profiles = try JSONDecoder().decode([Profile].self, from: data)
        } catch {
            print("Failed to decode profiles: \(error)")
        }
    }

    private func saveSettings() {
        do {
            let data = try JSONEncoder().encode(settings)
            UserDefaults.standard.set(data, forKey: settingsKey)
        } catch {
            print("Failed to encode settings: \(error)")
        }
    }

    private func loadSettings() {
        guard let data = UserDefaults.standard.data(forKey: settingsKey) else { return }
        do {
            settings = try JSONDecoder().decode(AppSettings.self, from: data)
        } catch {
            print("Failed to decode settings: \(error)")
        }
    }
}
