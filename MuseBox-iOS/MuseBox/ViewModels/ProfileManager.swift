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
///   either of the above with a scheme prefix: "http://", "https://",
///   "socks5://" — a scheme prefix WINS over the profile's proxyType picker.
///
/// Protocols (all three are real ProxyConfiguration initializers from
/// Apple's Network framework — no tunnelling hacks):
///   http   -> ProxyConfiguration(httpCONNECTProxy:tlsOptions: nil)
///   https  -> ProxyConfiguration(httpCONNECTProxy:tlsOptions: NWProtocolTLS.Options())
///   socks5 -> ProxyConfiguration(socksv5Proxy:)
public enum ProxySupport {
    public struct ParsedProxy {
        public var host: String
        public var port: Int
        public var username: String?
        public var password: String?
        /// Scheme stripped from the pasted string ("http"/"https"/"socks5"),
        /// nil when the string had no scheme prefix.
        public var scheme: String?
    }

    public static func parse(_ raw: String) -> ParsedProxy? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }

        // Strip (and remember) a scheme prefix before splitting host/port.
        var scheme: String? = nil
        var rest = trimmed
        for (prefix, name) in [("https://", "https"), ("socks5://", "socks5"), ("socks://", "socks5"), ("http://", "http")] {
            if rest.lowercased().hasPrefix(prefix) {
                scheme = name
                rest = String(rest.dropFirst(prefix.count))
                break
            }
        }

        var hostPort = rest
        var username: String? = nil
        var password: String? = nil

        if let atIndex = rest.lastIndex(of: "@") {
            let userInfo = String(rest[..<atIndex])
            hostPort = String(rest[rest.index(after: atIndex)...])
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

        return ParsedProxy(host: host, port: port, username: username, password: password, scheme: scheme)
    }

    /// Normalizes a proxyType picker value / scheme to "http"|"https"|"socks5".
    public static func normalizedType(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "https": return "https"
        case "socks5", "socks": return "socks5"
        default: return "http"
        }
    }

    /// Builds the [ProxyConfiguration] to assign to a WKWebsiteDataStore or a
    /// URLSessionConfiguration. Empty array = no proxy (direct connection).
    ///
    /// `type` is the profile's proxyType picker value; a scheme prefix in
    /// the proxy string itself overrides it.
    ///
    /// NOTE (WebKit behaviour): proxyConfigurations is only picked up by web
    /// content processes created AFTER it is set. Changing a profile's proxy
    /// therefore requires recreating its WKWebView — BrowserView keys its
    /// web views by the proxy string so an edit forces a fresh web view.
    @available(iOS 17.0, *)
    public static func proxyConfigurations(from raw: String, type: String = "http") -> [ProxyConfiguration] {
        guard let parsed = parse(raw),
              let port = NWEndpoint.Port(rawValue: UInt16(parsed.port)) else { return [] }

        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(parsed.host), port: port)
        let resolvedType = parsed.scheme.map { normalizedType($0) } ?? normalizedType(type)

        var config: ProxyConfiguration
        switch resolvedType {
        case "https":
            // HTTP CONNECT tunnelled over TLS to the proxy itself.
            config = ProxyConfiguration(httpCONNECTProxy: endpoint, tlsOptions: NWProtocolTLS.Options())
        case "socks5":
            config = ProxyConfiguration(socksv5Proxy: endpoint)
        default:
            config = ProxyConfiguration(httpCONNECTProxy: endpoint, tlsOptions: nil)
        }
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
    /// v3.1: YouTube sign-in state. A YouTube login leaves its session
    /// cookies on youtube.com (not on a google.* domain), so it is checked
    /// separately from the Google/Gmail state above.
    public var youtube: Bool = false
    /// v3.1: Zalo sign-in state — HEURISTIC. There is no public cookie
    /// contract for chat.zalo.me; the check requires a cookie on a zalo.me
    /// domain whose name contains "zpw" (Zalo web's own session cookie
    /// family) or "session". A random zalo.me cookie (tracking etc.) does
    /// NOT count, but a renamed session cookie could still be missed.
    public var zalo: Bool = false
    /// Heuristic only: true when a cookie whose name contains "session"
    /// exists on claude.ai / muse.ai in this profile's store. Cookie names
    /// on those services are not a public contract, so this can be wrong —
    /// facebook (c_user), google (SID/SAPISID/HSID/SSID) and youtube
    /// (SAPISID/LOGIN_INFO/...) are the reliable signals.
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
    // v3.1: settings key bumped so a previously saved settings blob (which
    // still carries the old iOS 17_5 default user agent) cannot override the
    // new Safari iOS 18 default UA. Settings are just view preferences, so
    // resetting them once is harmless.
    private let settingsKey = "ocs_long_at_settings_v3"

    // v3.4: the iOS 16 fallback store cache lived here. Removed with the
    // rest of the iOS <17 fallback when the deployment floor went back
    // to 17.0 (owner's device runs iOS 18.7 — see BAO-CAO-VA-V3.4.md).

    public init() {
        loadSettings()
        loadProfiles()
        // v3: NO seeded/sample profiles. A fresh install starts with an
        // empty list and the UI shows a "create your first profile" state.
    }

    // MARK: - Data Store Isolation (iOS 17+)

    /// Returns the profile's OWN persistent data store (identified by the
    /// profile's UUID) and applies the profile's proxy to it.
    /// v3.4: deployment floor is 17.0 again (owner confirmed iOS 18.7),
    /// so the iOS 16 non-persistent fallback + UserDefaults cookie
    /// mirroring are gone — this is the only store path now.
    public func websiteDataStore(for profile: Profile) -> WKWebsiteDataStore {
        let store = WKWebsiteDataStore(forIdentifier: profile.id)
        store.proxyConfigurations = ProxySupport.proxyConfigurations(from: profile.proxy, type: profile.proxyType)
        return store
    }

    public func clearData(for profile: Profile) async {
        do {
            try await WKWebsiteDataStore.remove(forIdentifier: profile.id)
        } catch {
            print("Error clearing data store for \(profile.id): \(error.localizedDescription)")
        }

        // Also clear browsing history for this profile
        clearHistory(for: profile.id)
    }

    // MARK: - Real login status from cookies

    public func refreshLoginStatus(for profile: Profile) {
        let store = websiteDataStore(for: profile)
        store.httpCookieStore.getAllCookies { [weak self] cookies in
            var status = LoginStatus()
            status.checkedAt = Date()
            // Session cookie names Google sets after a real sign-in.
            let googleCookieNames: Set<String> = ["SID", "SAPISID", "HSID", "SSID"]
            let youtubeCookieNames: Set<String> = ["SAPISID", "SID", "HSID", "SSID", "LOGIN_INFO"]
            for cookie in cookies {
                let domain = cookie.domain.lowercased()
                if domain.contains("facebook.com") && cookie.name == "c_user" {
                    status.facebook = true
                }
                if domain.contains("google.") && googleCookieNames.contains(cookie.name) {
                    status.google = true
                }
                // A YouTube login stores its session on youtube.com, so it
                // must be detected there — checking google.* alone misses it.
                if domain.contains("youtube.com") && youtubeCookieNames.contains(cookie.name) {
                    status.youtube = true
                }
                // Zalo (heuristic, see LoginStatus.zalo): a session-ish
                // cookie on a zalo.me domain.
                if domain.contains("zalo.me") {
                    let cookieName = cookie.name.lowercased()
                    if cookieName.contains("zpw") || cookieName.contains("session") {
                        status.zalo = true
                    }
                }
                if (domain.contains("claude.ai") || domain.contains("muse.ai"))
                    && cookie.name.lowercased().contains("session") {
                    status.claude = true
                }
            }
            Task { @MainActor in
                self?.loginStatuses[profile.id] = status
                // v3.4: session persistence is handled natively by the
                // persistent WKWebsiteDataStore (floor iOS 17) — the old
                // iOS 16 saveCookies-to-UserDefaults call is gone.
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
        // v3.4: floor is iOS 17, so the proxyConfigurations path is
        // unconditional now (the old #available else-branch that tested
        // over the direct connection is gone).
        let config = URLSessionConfiguration.ephemeral
        config.proxyConfigurations = ProxySupport.proxyConfigurations(from: profile.proxy, type: profile.proxyType)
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
        // v3.4 PERF: the old guard required the incoming title to equal
        // the stored one, but the url KVO observer usually passes an
        // EMPTY (or stale) title — so the guard almost never fired and
        // every KVO tick republished + re-saved the whole model. An
        // empty incoming title means "no title change": treat the call
        // as a no-op when the URL is unchanged too.
        if profiles[index].tabs[tabIndex].url == url
            && (title.isEmpty || profiles[index].tabs[tabIndex].title == title) { return }
        profiles[index].tabs[tabIndex].url = url
        if !title.isEmpty { profiles[index].tabs[tabIndex].title = title }
        profiles[index].lastVisitedUrl = url
        profiles[index].lastActiveAt = Date()
        saveProfiles()
    }

    /// Opens or updates the active tab (or switches to an existing matching tab)
    /// to load a target URL when launching the browser from a card button (e.g. Leak Check).
    @discardableResult
    public func openUrlInProfile(_ profile: Profile, url: String) -> Profile {
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return profile }
        profiles[index].lastVisitedUrl = url
        if let existing = profiles[index].tabs.first(where: { $0.url.contains("browserleaks.com") && url.contains("browserleaks.com") }) {
            profiles[index].activeTabId = existing.id
        } else {
            let tab = BrowserTab(url: url, title: "BrowserLeaks")
            profiles[index].tabs.append(tab)
            profiles[index].activeTabId = tab.id
        }
        saveProfiles()
        return profiles[index]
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

    /// v3.1 (CRUD rule): single history entries are deletable too, not
    /// just "clear all". Identified by the HistoryItem's stable id.
    public func removeHistoryItem(profileId: UUID, itemId: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        profiles[index].history.removeAll(where: { $0.id == itemId })
        saveProfiles()
    }

    /// v3.1: closes every tab of the profile and immediately replaces
    /// them with ONE fresh tab on the profile's home page, so a profile
    /// can never end up in a 0-tab state.
    public func closeAllTabs(profileId: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        let fresh = BrowserTab(url: profiles[index].effectiveHomePage)
        profiles[index].tabs = [fresh]
        profiles[index].activeTabId = fresh.id
        saveProfiles()
    }

    /// v3.1: wipes ONLY cache-type data of the profile's store — cookies
    /// and local storage (and therefore logins) are kept. Used by the
    /// storage section in the detail sheet and by the per-profile
    /// "auto clear cache when the browser closes" toggle.
    public func clearCacheOnly(for profile: Profile, completion: (() -> Void)? = nil) {
        let store = websiteDataStore(for: profile)
        let cacheTypes: Set<String> = [
            WKWebsiteDataTypeDiskCache,
            WKWebsiteDataTypeMemoryCache,
            WKWebsiteDataTypeServiceWorkerRegistrations,
            WKWebsiteDataTypeOfflineWebApplicationCache
        ]
        store.removeData(ofTypes: cacheTypes, modifiedSince: Date(timeIntervalSince1970: 0)) {
            completion?()
        }
    }

    /// v3.1: the app's last-resort delete path — removes EVERY profile,
    /// every per-profile website data store, and resets the app settings
    /// to defaults.
    public func resetEverything() {
        let all = profiles
        profiles = []
        loginStatuses = [:]
        saveProfiles()
        settings = AppSettings.default
        persistSettings()
        Task {
            for profile in all {
                await clearData(for: profile)
            }
        }
    }

    // MARK: - Bookmarks / Favourites (per profile, persisted with the profile)

    public func isBookmarked(profileId: UUID, url: String) -> Bool {
        guard let profile = profiles.first(where: { $0.id == profileId }) else { return false }
        return profile.bookmarks.contains(where: { $0.url == url })
    }

    public func addBookmark(profileId: UUID, url: String, title: String) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        if profiles[index].bookmarks.contains(where: { $0.url == url }) { return }
        let bookmark = WebBookmark(title: title.isEmpty ? url : title, url: url)
        profiles[index].bookmarks.insert(bookmark, at: 0)
        saveProfiles()
    }

    public func removeBookmark(profileId: UUID, bookmarkId: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        profiles[index].bookmarks.removeAll(where: { $0.id == bookmarkId })
        saveProfiles()
    }

    /// v3.1 (CRUD rule): bookmarks can be renamed after creation.
    public func renameBookmark(profileId: UUID, bookmarkId: UUID, newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = profiles.firstIndex(where: { $0.id == profileId }),
              let bookmarkIndex = profiles[index].bookmarks.firstIndex(where: { $0.id == bookmarkId }) else { return }
        profiles[index].bookmarks[bookmarkIndex].title = trimmed
        saveProfiles()
    }

    public func removeBookmark(profileId: UUID, url: String) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        profiles[index].bookmarks.removeAll(where: { $0.url == url })
        saveProfiles()
    }

    /// Adds the page when it is not bookmarked yet, removes it when it is.
    /// Returns the new bookmarked state.
    @discardableResult
    public func toggleBookmark(profileId: UUID, url: String, title: String) -> Bool {
        if isBookmarked(profileId: profileId, url: url) {
            removeBookmark(profileId: profileId, url: url)
            return false
        }
        addBookmark(profileId: profileId, url: url, title: title)
        return true
    }

    // MARK: - Profile Management

    public func addProfile(
        name: String,
        group: String = "Muse AI",
        proxy: String = "",
        proxyType: String = "http",
        notes: String = "",
        type: ProfileType = .web
    ) {
        // v3.1: the profile starts life on its type's home page — the
        // first tab opens there, not on a hardcoded default site.
        let firstTab = BrowserTab(url: type.homePage)
        let sameTypeCount = profiles.filter { $0.profileType == type }.count
        let newProfile = Profile(
            name: name.isEmpty ? "\(type.namePrefix) \(sameTypeCount + 1)" : name,
            group: group.isEmpty ? type.groupName : group,
            notes: notes,
            proxy: proxy,
            proxyType: ProxySupport.normalizedType(proxyType),
            lastVisitedUrl: type.homePage,
            status: .active,
            tabs: [firstTab],
            activeTabId: firstTab.id,
            type: type.rawValue
        )
        profiles.append(newProfile)
        saveProfiles()
    }

    public func batchCreateProfiles(prefix: String = "Muse", count: Int = 10, group: String = "Muse AI", type: ProfileType = .claude, proxies: [String] = [], proxyType: String = "http") {
        let startIndex = profiles.filter { $0.profileType == type }.count + 1
        for i in 0..<count {
            let name = "\(prefix) \(startIndex + i)"
            let firstTab = BrowserTab(url: type.homePage)
            // v3.1: pasted proxy list is dealt out in order — profile i
            // gets line i; when the list runs out the proxy stays empty.
            let assignedProxy = i < proxies.count ? proxies[i] : ""
            let profile = Profile(
                name: name,
                group: group,
                proxy: assignedProxy,
                proxyType: ProxySupport.normalizedType(proxyType),
                lastVisitedUrl: type.homePage,
                status: .active,
                tabs: [firstTab],
                activeTabId: firstTab.id,
                type: type.rawValue
            )
            profiles.append(profile)
        }
        saveProfiles()
    }

    /// v3.1: creates a new profile copying ONLY the configuration of the
    /// source (type, group, proxy, proxyType, user agent, utility toggles).
    /// Cookies and login sessions are NOT copied and cannot be: the copy
    /// gets a brand-new UUID, hence a brand-new WKWebsiteDataStore — iOS
    /// gives no way to export another profile's cookies into it.
    public func duplicateProfile(from source: Profile) {
        let firstTab = BrowserTab(url: source.lastVisitedUrl)
        let copy = Profile(
            name: source.name + " (bản sao)",
            group: source.group,
            notes: source.notes,
            proxy: source.proxy,
            proxyType: source.proxyType,
            userAgent: source.userAgent,
            lastVisitedUrl: source.lastVisitedUrl,
            status: .active,
            tabs: [firstTab],
            activeTabId: firstTab.id,
            adBlockEnabled: source.adBlockEnabled,
            darkModeEnabled: source.darkModeEnabled,
            desktopMode: source.desktopMode,
            type: source.type
        )
        profiles.append(copy)
        saveProfiles()
    }

    /// Persists the current settings. (saveSettings() existed but was
    /// never called in the pushed build, so settings changes were lost
    /// on relaunch — the Face ID toggle in v3.1 depends on this.)
    public func persistSettings() {
        saveSettings()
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

    // MARK: - Backup & Restore (v3.1: async, includes cookies)

    public enum RestoreOutcome: Error {
        case success
        case needsPassword
        case wrongPassword
        case failure
    }

    /// Collects every cookie of the given profiles from their own data
    /// stores. Each profile's cookies come from its own store only —
    /// stores are isolated per profile id.
    private func collectCookies(for targetProfiles: [Profile], completion: @escaping ([String: [CookieBackup]]) -> Void) {
        var result: [String: [CookieBackup]] = [:]
        let lock = NSLock()
        let group = DispatchGroup()
        for profile in targetProfiles {
            group.enter()
            websiteDataStore(for: profile).httpCookieStore.getAllCookies { cookies in
                lock.lock()
                result[profile.id.uuidString] = cookies.map { CookieBackup(cookie: $0) }
                lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) {
            completion(result)
        }
    }

    /// Writes cookies from a payload back into the profiles' stores.
    /// IMPORTANT: this must finish before the user opens a restored
    /// profile in the browser, otherwise the site loads without the
    /// restored session. Expired cookies are skipped.
    private func writeCookies(payload: BackupPayload, idMapping: [String: String], completion: @escaping () -> Void) {
        guard let cookiesByProfile = payload.cookies, !cookiesByProfile.isEmpty else {
            completion()
            return
        }
        let group = DispatchGroup()
        let now = Date()
        for profile in profiles {
            let sourceId = idMapping.first(where: { $0.value == profile.id.uuidString })?.key ?? profile.id.uuidString
            guard let list = cookiesByProfile[sourceId] else { continue }
            let cookieStore = websiteDataStore(for: profile).httpCookieStore
            for backup in list {
                if let expires = backup.expiresDate, expires < now { continue }
                guard let cookie = backup.makeHTTPCookie() else { continue }
                group.enter()
                cookieStore.setCookie(cookie) {
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            completion()
        }
    }

    private func loadPayload(from fileURL: URL, password: String?) -> Result<BackupPayload, RestoreOutcome> {
        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { fileURL.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: fileURL) else {
            return .failure(.failure)
        }
        do {
            return .success(try BackupManager.shared.loadPayload(from: data, password: password))
        } catch BackupFileError.needsPassword {
            return .failure(.needsPassword)
        } catch BackupFileError.wrongPassword {
            return .failure(.wrongPassword)
        } catch {
            return .failure(.failure)
        }
    }

    /// Exports ALL profiles plus their cookies. Optional password
    /// encrypts the file (.ocsbackup).
    public func exportBackup(password: String?, completion: @escaping (URL?) -> Void) {
        collectCookies(for: profiles) { cookies in
            let payload = BackupPayload(profiles: self.profiles, cookies: cookies)
            let url = BackupManager.shared.writeBackup(payload: payload, password: password)
            DispatchQueue.main.async {
                completion(url)
            }
        }
    }

    /// Restores a full backup. Cookies are written into each profile's
    /// store BEFORE the completion fires, so opening a profile right
    /// after a restore already sees its session.
    public func restoreBackup(from fileURL: URL, password: String?, completion: @escaping (RestoreOutcome) -> Void) {
        switch loadPayload(from: fileURL, password: password) {
        case .failure(let outcome):
            completion(outcome)
        case .success(let payload):
            self.profiles = payload.profiles
            saveProfiles()
            writeCookies(payload: payload, idMapping: [:]) { [weak self] in
                self?.refreshAllLoginStatuses()
                completion(.success)
            }
        }
    }

    // MARK: - Single-profile export / import (v3.1)

    /// Exports ONE profile (with its cookies) as a standalone file.
    public func exportSingleProfile(_ profile: Profile, password: String?, completion: @escaping (URL?) -> Void) {
        collectCookies(for: [profile]) { cookies in
            let payload = BackupPayload(profiles: [profile], cookies: cookies)
            let name = "OCS_Profile_\(BackupManager.sanitizedFileName(profile.name))"
            let url = BackupManager.shared.writeBackup(payload: payload, password: password, fileName: name)
            DispatchQueue.main.async {
                completion(url)
            }
        }
    }

    /// Exports every profile as its OWN file inside one folder:
    /// Documents/OCS-Backup-<timestamp>/<Profile name>.json
    /// Duplicate profile names get a numeric suffix. Completion returns
    /// the folder URL so the caller can share the whole folder.
    public func exportEachProfileToFolder(password: String?, completion: @escaping (URL?) -> Void) {
        collectCookies(for: profiles) { cookies in
            guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let folder = documents.appendingPathComponent("OCS-Backup-\(BackupManager.dateStamp())", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            } catch {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            var usedNames = Set<String>()
            for profile in self.profiles {
                let payload = BackupPayload(
                    profiles: [profile],
                    cookies: [profile.id.uuidString: cookies[profile.id.uuidString] ?? []]
                )
                let base = BackupManager.sanitizedFileName(profile.name)
                var candidate = base
                var suffix = 2
                while usedNames.contains(candidate.lowercased()) {
                    candidate = "\(base)-\(suffix)"
                    suffix += 1
                }
                usedNames.insert(candidate.lowercased())
                _ = BackupManager.shared.writeBackup(payload: payload, password: password, fileName: candidate, folder: folder)
            }
            DispatchQueue.main.async {
                completion(folder)
            }
        }
    }

    /// Imports a single-profile file as a NEW profile (new id, name gets
    /// " (nhập)"). Its cookies are written into the NEW profile's store,
    /// so an exported logged-in profile comes back logged in.
    /// The imported profile is a normal Profile afterwards: it can be
    /// edited, duplicated and deleted through the same paths as a
    /// hand-created one.
    public func importProfile(from fileURL: URL, password: String?, completion: @escaping (RestoreOutcome) -> Void) {
        switch loadPayload(from: fileURL, password: password) {
        case .failure(let outcome):
            completion(outcome)
        case .success(let payload):
            guard let source = payload.profiles.first else {
                completion(.failure)
                return
            }
            var copy = source
            let oldId = source.id.uuidString
            copy.id = UUID()
            copy.name = source.name + " (nhập)"
            if copy.tabs.isEmpty {
                let tab = BrowserTab(url: copy.effectiveHomePage)
                copy.tabs = [tab]
                copy.activeTabId = tab.id
            }
            profiles.append(copy)
            saveProfiles()
            writeCookies(payload: payload, idMapping: [oldId: copy.id.uuidString]) { [weak self] in
                self?.refreshLoginStatus(for: copy)
                completion(.success)
            }
        }
    }

    // MARK: - Per-profile saved files (v3.1)

    /// Every profile gets its own folder for files saved from the
    /// browser (page PDFs, page snapshots):
    /// Documents/Profiles/<profile UUID>/
    public func profileFilesDirectory(for profileId: UUID) -> URL? {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = documents
            .appendingPathComponent("Profiles", isDirectory: true)
            .appendingPathComponent(profileId.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public func savedFilesCount(for profileId: UUID) -> Int {
        guard let dir = profileFilesDirectory(for: profileId),
              let items = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else {
            return 0
        }
        return items.count
    }

    /// Saves data into the profile's own folder with a timestamped name
    /// and returns the file URL (also usable for sharing).
    public func saveBrowserFile(data: Data, profile: Profile, baseName: String, fileExtension: String) -> URL? {
        guard let dir = profileFilesDirectory(for: profile.id) else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "\(BackupManager.sanitizedFileName(baseName))-\(formatter.string(from: Date())).\(fileExtension)"
        let url = dir.appendingPathComponent(name)
        do {
            try data.write(to: url)
            return url
        } catch {
            print("Failed to save browser file: \(error)")
            return nil
        }
    }

    // MARK: - Helpers & Stats

    public var allGroups: [String] {
        let set = Set(profiles.map { $0.group })
        let defaults = ["Facebook", "YouTube", "Zalo", "Gmail", "Muse AI"]
        var result: [String] = []
        for d in defaults {
            if set.contains(d) { result.append(d) }
        }
        for s in set.sorted() {
            if !result.contains(s) { result.append(s) }
        }
        return result.isEmpty ? defaults : result
    }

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

    // v3.4 PERF (main jank fix): saveProfiles() used to JSON-encode the
    // ENTIRE profiles array (every profile's tabs + up to 100 history
    // items + bookmarks) synchronously on the main thread, and it is
    // called from ~25 mutation sites — including the per-navigation hot
    // path (url KVO -> updateTab + logHistory, title KVO -> updateTab),
    // so a single page load triggered several full encodes and visibly
    // stuttered the UI. Now mutations coalesce: the actual encode runs
    // once, 0.5s after the last mutation in a burst, on a background
    // queue, from a value-type snapshot. Call sites are unchanged.
    private let saveQueue = DispatchQueue(label: "com.ocslongat.profile-save", qos: .utility)
    private var pendingSaveWork: DispatchWorkItem?

    private func saveProfiles() {
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in self?.saveProfiles() }
            return
        }
        pendingSaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            let snapshot = self.profiles
            let key = self.saveKey
            self.saveQueue.async {
                do {
                    let data = try JSONEncoder().encode(snapshot)
                    UserDefaults.standard.set(data, forKey: key)
                } catch {
                    print("Failed to encode profiles: \(error)")
                }
            }
        }
        pendingSaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// v3.4 (per Antigravity review): force any pending debounced save
    /// to disk NOW, synchronously, so a change made inside the 0.5s
    /// debounce window is never lost when the app is backgrounded or
    /// swiped away. Called from ContentView (scenePhase == .background)
    /// and BrowserView.onDisappear. Safe to call when nothing is
    /// pending — it simply writes the current state.
    public func flushPendingSave() {
        if !Thread.isMainThread {
            DispatchQueue.main.async { [weak self] in self?.flushPendingSave() }
            return
        }
        pendingSaveWork?.cancel()
        pendingSaveWork = nil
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

    // MARK: - Local Server Sync (OTA Update without rebuilding IPA)

    public func formatServerUrl(_ raw: String) -> String {
        var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return "" }
        if !clean.lowercased().hasPrefix("http://") && !clean.lowercased().hasPrefix("https://") {
            clean = "http://" + clean
        }
        if clean.hasSuffix("/") {
            clean = String(clean.dropLast())
        }
        return clean
    }

    public func testServerConnection(ip: String, completion: @escaping (Result<String, Error>) -> Void) {
        let base = formatServerUrl(ip)
        guard let url = URL(string: "\(base)/api/status") else {
            completion(.failure(NSError(domain: "ServerSync", code: -1, userInfo: [NSLocalizedDescriptionKey: "Địa chỉ IP/URL không hợp lệ"])))
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 5
        URLSession.shared.dataTask(with: req) { data, _, error in
            if let error = error {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let status = json["status"] as? String, status == "ok" else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "ServerSync", code: -1, userInfo: [NSLocalizedDescriptionKey: "Server phản hồi không đúng chuẩn"])))
                }
                return
            }
            let version = json["version"] as? String ?? "v3.1"
            DispatchQueue.main.async {
                completion(.success("Kết nối thành công! Server: \(version)"))
            }
        }.resume()
    }

    public func syncProfilesFromServer(ip: String, completion: @escaping (Result<Int, Error>) -> Void) {
        let base = formatServerUrl(ip)
        guard let url = URL(string: "\(base)/api/sync") else {
            completion(.failure(NSError(domain: "ServerSync", code: -1, userInfo: [NSLocalizedDescriptionKey: "Địa chỉ IP/URL không hợp lệ"])))
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        URLSession.shared.dataTask(with: req) { [weak self] data, _, error in
            if let error = error {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }
            guard let data = data,
                  let serverProfiles = try? JSONDecoder().decode([Profile].self, from: data) else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "ServerSync", code: -1, userInfo: [NSLocalizedDescriptionKey: "Không đọc được dữ liệu profile từ server"])))
                }
                return
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.profiles = serverProfiles
                self.saveProfiles()
                completion(.success(serverProfiles.count))
            }
        }.resume()
    }
}

// MARK: - Anti-Detect Engine (v3.3)
/// Injects deterministic per-profile fingerprint protection (Canvas 2D + WebGL,
/// WebGL ReadPixels & Renderer, AudioContext, ClientRects/TextMetrics, Hardware Concurrency,
/// MediaDevices, and WebRTC LAN/Proxy leak masking) at .atDocumentStart.
public struct AntiDetectEngine {
    public static func script(for profile: Profile) -> String {
        let seed = profile.antiDetectSeed
        let chosenRenderer = profile.spoofedGpuRenderer
        let cores = profile.spoofedCores
        let hasProxy = !profile.proxy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return """
        (function() {
            'use strict';
            // v3.4: the install guard used to be a plain enumerable window
            // property literally named "__ocs_antidetect_installed" — a
            // self-describing beacon for any fingerprint checker that
            // enumerates window. Now a non-enumerable property under a
            // neutral key.
            try {
                if (Object.getOwnPropertyDescriptor(window, '__wk_rid')) return;
                Object.defineProperty(window, '__wk_rid', { value: true, enumerable: false, configurable: true });
            } catch(e) { return; }

            // v3.4: native-code cloaking. Every prototype method replaced
            // below registers itself here so Function.prototype.toString
            // reports "[native code]" instead of leaking the hook's JS
            // source — previously the single easiest tamper check there
            // was (call toString on any hooked method and read the code).
            const __nativeToString = Function.prototype.toString;
            const __cloaked = new WeakMap();
            function __cloak(fn, name) {
                if (typeof fn !== 'function') return;
                try {
                    __cloaked.set(fn, 'function ' + name + '() { [native code] }');
                    Object.defineProperty(fn, 'name', { value: name, configurable: true });
                } catch(e) {}
            }
            Function.prototype.toString = function() {
                if (__cloaked.has(this)) return __cloaked.get(this);
                return __nativeToString.call(this);
            };
            __cloak(Function.prototype.toString, 'toString');

            const SEED = \(seed);
            const TARGET_RENDERER = '\(chosenRenderer)';
            const TARGET_CORES = \(cores);
            const HAS_PROXY = \(hasProxy ? "true" : "false");

            function detHash(a, b) {
                let x = ((a ^ Math.imul(b | 0, 0x9e3779b1)) >>> 0);
                x = Math.imul(x ^ (x >>> 16), 0x85ebca6b) >>> 0;
                x = Math.imul(x ^ (x >>> 13), 0xc2b2ae35) >>> 0;
                return (x ^ (x >>> 16)) >>> 0;
            }

            function perturbPixelBytes(d) {
                if (!d || d.length < 4) return;
                const totalPixels = (d.length / 4) | 0;
                const step = Math.max(1, Math.floor(totalPixels / 1024)) * 4;
                for (let i = 0; i < d.length; i += step) {
                    if (d[i + 3] === 0) continue;
                    const h = detHash(SEED, i);
                    const ch = h % 3;
                    const bit = ((h >>> 3) % 3) + 1;
                    const idx = i + ch;
                    d[idx] = d[idx] > 127 ? (d[idx] - bit) : (d[idx] + bit);
                }
            }

            // 1. CANVAS 2D & WEBGL FINGERPRINT PROTECTION
            try {
                const origGetContext = HTMLCanvasElement.prototype.getContext;
                HTMLCanvasElement.prototype.getContext = function(type, attrs) {
                    if (type === 'webgl' || type === 'webgl2' || type === 'experimental-webgl') {
                        const nextAttrs = Object.assign({}, attrs || {}, { preserveDrawingBuffer: true });
                        return origGetContext.call(this, type, nextAttrs);
                    }
                    return origGetContext.apply(this, arguments);
                };
                __cloak(HTMLCanvasElement.prototype.getContext, 'getContext');

                const origGetImageData = CanvasRenderingContext2D.prototype.getImageData;
                CanvasRenderingContext2D.prototype.getImageData = function(sx, sy, sw, sh) {
                    const imgData = origGetImageData.apply(this, arguments);
                    // v3.4 PERF: skip perturbation for very large regions —
                    // games/editors read big pixel blocks every frame and
                    // paid for noise they never needed; fingerprint
                    // canvases are small (well under 1 MP).
                    try { if (Math.abs(sw * sh) <= 1048576) perturbPixelBytes(imgData.data); } catch(e) {}
                    return imgData;
                };
                __cloak(CanvasRenderingContext2D.prototype.getImageData, 'getImageData');

                function makePerturbedCopy(canvas) {
                    const copy = document.createElement('canvas');
                    copy.width = canvas.width;
                    copy.height = canvas.height;
                    const c2d = origGetContext.call(copy, '2d');
                    if (!c2d) return null;
                    c2d.drawImage(canvas, 0, 0);
                    const img = origGetImageData.call(c2d, 0, 0, copy.width, copy.height);
                    perturbPixelBytes(img.data);
                    c2d.putImageData(img, 0, 0);
                    return copy;
                }

                const origToDataURL = HTMLCanvasElement.prototype.toDataURL;
                HTMLCanvasElement.prototype.toDataURL = function() {
                    // v3.4 PERF: the perturbed-copy path costs two full
                    // canvas copies; only pay it for fingerprint-sized
                    // canvases (<= 1 MP), never for editor/game canvases.
                    if (this.width > 0 && this.height > 0 && (this.width * this.height) <= 1048576) {
                        try {
                            const copy = makePerturbedCopy(this);
                            if (copy) return origToDataURL.apply(copy, arguments);
                        } catch(e) {}
                    }
                    return origToDataURL.apply(this, arguments);
                };
                __cloak(HTMLCanvasElement.prototype.toDataURL, 'toDataURL');

                const origToBlob = HTMLCanvasElement.prototype.toBlob;
                HTMLCanvasElement.prototype.toBlob = function() {
                    if (this.width > 0 && this.height > 0 && (this.width * this.height) <= 1048576) {
                        try {
                            const copy = makePerturbedCopy(this);
                            if (copy) return origToBlob.apply(copy, arguments);
                        } catch(e) {}
                    }
                    return origToBlob.apply(this, arguments);
                };
                __cloak(HTMLCanvasElement.prototype.toBlob, 'toBlob');
            } catch(e) {}

            // 2. WEBGL PARAMETERS & READPIXELS PROTECTION
            try {
                function hookGL(proto) {
                    if (!proto) return;
                    const origGetParam = proto.getParameter;
                    proto.getParameter = function(param) {
                        if (param === 0x9245) return 'Apple Inc.';
                        if (param === 0x9246) return TARGET_RENDERER;
                        if (param === 0x1F00) return 'WebKit';
                        if (param === 0x1F01) return 'WebKit WebGL';
                        return origGetParam.apply(this, arguments);
                    };
                    __cloak(proto.getParameter, 'getParameter');

                    if (proto.readPixels) {
                        const origReadPixels = proto.readPixels;
                        proto.readPixels = function(x, y, w, h, format, type, pixels) {
                            const res = origReadPixels.apply(this, arguments);
                            try {
                                if (pixels && pixels.length) {
                                    perturbPixelBytes(pixels);
                                }
                            } catch(e) {}
                            return res;
                        };
                        __cloak(proto.readPixels, 'readPixels');
                    }
                }
                if (window.WebGLRenderingContext) hookGL(WebGLRenderingContext.prototype);
                if (window.WebGL2RenderingContext) hookGL(WebGL2RenderingContext.prototype);
            } catch(e) {}

            // 3. AUDIO FINGERPRINT PROTECTION (WeakSet prevents double-mutation)
            try {
                const patchedAudio = new WeakSet();
                function applyAudioNoise(arr, channelOffset) {
                    if (!arr || !arr.length) return;
                    const step = Math.max(1, Math.floor(arr.length / 512));
                    for (let i = 0; i < arr.length; i += step) {
                        const h = detHash(SEED + (channelOffset || 0), i);
                        const delta = ((h % 199) - 99) * 0.00000001;
                        arr[i] += delta;
                    }
                }

                if (window.AudioBuffer) {
                    const origGetChannelData = AudioBuffer.prototype.getChannelData;
                    AudioBuffer.prototype.getChannelData = function(channel) {
                        const buffer = origGetChannelData.apply(this, arguments);
                        if (!patchedAudio.has(this)) {
                            patchedAudio.add(this);
                            applyAudioNoise(buffer, channel);
                        }
                        return buffer;
                    };
                    __cloak(AudioBuffer.prototype.getChannelData, 'getChannelData');

                    if (AudioBuffer.prototype.copyFromChannel) {
                        const origCopy = AudioBuffer.prototype.copyFromChannel;
                        AudioBuffer.prototype.copyFromChannel = function(dest, channelNumber, startInChannel) {
                            origCopy.apply(this, arguments);
                            if (!patchedAudio.has(this)) {
                                // v3.4 BUGFIX: this branch checked the
                                // WeakSet but never added the buffer, so
                                // EVERY copyFromChannel call re-noised the
                                // destination — repeated calls accumulated
                                // drift in the copied audio data.
                                patchedAudio.add(this);
                                applyAudioNoise(dest, (channelNumber || 0) + (startInChannel || 0));
                            }
                        };
                        __cloak(AudioBuffer.prototype.copyFromChannel, 'copyFromChannel');
                    }
                }

                if (window.AnalyserNode && AnalyserNode.prototype.getFloatFrequencyData) {
                    const origGetFloat = AnalyserNode.prototype.getFloatFrequencyData;
                    AnalyserNode.prototype.getFloatFrequencyData = function(array) {
                        origGetFloat.apply(this, arguments);
                        applyAudioNoise(array, 7);
                    };
                    __cloak(AnalyserNode.prototype.getFloatFrequencyData, 'getFloatFrequencyData');
                }
            } catch(e) {}

            // 4. CLIENTRECTS & TEXTMETRICS (FONTS) PROTECTION
            try {
                function jitterRect(rect) {
                    if (!rect || (rect.width === 0 && rect.height === 0)) return rect;
                    const key = Math.round(rect.width * 100) ^ Math.round(rect.height * 100);
                    const off = ((detHash(SEED, key) % 89) + 11) * 0.00001;
                    return new DOMRect(rect.x + off, rect.y + off, rect.width + off, rect.height + off);
                }

                const origElemRect = Element.prototype.getBoundingClientRect;
                Element.prototype.getBoundingClientRect = function() {
                    return jitterRect(origElemRect.apply(this, arguments));
                };
                __cloak(Element.prototype.getBoundingClientRect, 'getBoundingClientRect');

                if (window.Range && Range.prototype.getBoundingClientRect) {
                    const origRangeRect = Range.prototype.getBoundingClientRect;
                    Range.prototype.getBoundingClientRect = function() {
                        return jitterRect(origRangeRect.apply(this, arguments));
                    };
                    __cloak(Range.prototype.getBoundingClientRect, 'getBoundingClientRect');
                }

                if (window.CanvasRenderingContext2D && CanvasRenderingContext2D.prototype.measureText) {
                    const origMeasure = CanvasRenderingContext2D.prototype.measureText;
                    CanvasRenderingContext2D.prototype.measureText = function(text) {
                        const m = origMeasure.apply(this, arguments);
                        try {
                            const key = String(text || '').length * 31;
                            const off = ((detHash(SEED, key) % 73) + 7) * 0.00001;
                            Object.defineProperty(m, 'width', { value: m.width + off, configurable: true });
                        } catch(e) {}
                        return m;
                    };
                    __cloak(CanvasRenderingContext2D.prototype.measureText, 'measureText');
                }
            } catch(e) {}

            // 5. HARDWARE CONCURRENCY (iOS Safari natural range: 4, 6, 8)
            try {
                Object.defineProperty(Navigator.prototype, 'hardwareConcurrency', {
                    get: () => TARGET_CORES,
                    configurable: true,
                    enumerable: true
                });
            } catch(e) {}

            // 6. WEBRTC PRIVATE LAN / PROXY LEAK PROTECTION
            try {
                function cleanSdp(sdp) {
                    if (!sdp) return sdp;
                    return sdp.split('\\r\\n').filter(function(line) {
                        if (line.indexOf('a=candidate:') !== 0) return true;
                        if (HAS_PROXY && line.indexOf(' typ relay') === -1) return false;
                        if (/\\b(192\\.168\\.|10\\.|172\\.(1[6-9]|2[0-9]|3[0-1])\\.)/.test(line)) return false;
                        return true;
                    }).join('\\r\\n');
                }

                function shouldBlockCandidate(cand) {
                    if (!cand || !cand.candidate) return false;
                    const c = cand.candidate;
                    if (HAS_PROXY && c.indexOf(' typ relay') === -1) return true;
                    if (/\\b(192\\.168\\.|10\\.|172\\.(1[6-9]|2[0-9]|3[0-1])\\.)/.test(c)) return true;
                    return false;
                }

                const OrigPC = window.RTCPeerConnection || window.webkitRTCPeerConnection;
                if (OrigPC) {
                    const WrappedPC = function(config, constraints) {
                        const nextConfig = Object.assign({}, config || {});
                        if (HAS_PROXY) {
                            nextConfig.iceTransportPolicy = 'relay';
                        }
                        const pc = new OrigPC(nextConfig, constraints);
                        const origAddListener = pc.addEventListener.bind(pc);
                        pc.addEventListener = function(type, listener, options) {
                            if (type === 'icecandidate' && typeof listener === 'function') {
                                return origAddListener(type, function(ev) {
                                    if (ev && ev.candidate && shouldBlockCandidate(ev.candidate)) return;
                                    return listener.call(this, ev);
                                }, options);
                            }
                            return origAddListener(type, listener, options);
                        };
                        let userOnIce = null;
                        Object.defineProperty(pc, 'onicecandidate', {
                            get: () => userOnIce,
                            set: (fn) => {
                                userOnIce = fn;
                                origAddListener('icecandidate', function(ev) {
                                    if (ev && ev.candidate && shouldBlockCandidate(ev.candidate)) return;
                                    if (typeof fn === 'function') fn.call(this, ev);
                                });
                            },
                            configurable: true
                        });
                        const origCreateOffer = pc.createOffer.bind(pc);
                        pc.createOffer = function() {
                            return origCreateOffer.apply(this, arguments).then(function(offer) {
                                if (offer && offer.sdp) offer.sdp = cleanSdp(offer.sdp);
                                return offer;
                            });
                        };
                        // v3.4 BUGFIX: createAnswer produces an SDP with the
                        // same ICE candidates, but only createOffer was
                        // cleaned — answers leaked LAN/proxy candidates
                        // untouched. Clean both.
                        const origCreateAnswer = pc.createAnswer.bind(pc);
                        pc.createAnswer = function() {
                            return origCreateAnswer.apply(this, arguments).then(function(answer) {
                                if (answer && answer.sdp) answer.sdp = cleanSdp(answer.sdp);
                                return answer;
                            });
                        };
                        return pc;
                    };
                    WrappedPC.prototype = OrigPC.prototype;
                    __cloak(WrappedPC, 'RTCPeerConnection');
                    if (window.RTCPeerConnection) window.RTCPeerConnection = WrappedPC;
                    if (window.webkitRTCPeerConnection) window.webkitRTCPeerConnection = WrappedPC;
                }
            } catch(e) {}

            // 7. MEDIADEVICES HASH ISOLATION
            try {
                if (navigator.mediaDevices && navigator.mediaDevices.enumerateDevices) {
                    const origEnum = navigator.mediaDevices.enumerateDevices.bind(navigator.mediaDevices);
                    navigator.mediaDevices.enumerateDevices = function() {
                        return origEnum().then(function(list) {
                            return list.map(function(d, idx) {
                                const h1 = detHash(SEED, idx + 11).toString(16).padStart(8, '0');
                                const h2 = detHash(SEED, idx + 97).toString(16).padStart(8, '0');
                                return {
                                    deviceId: d.deviceId ? (h1 + h2 + h1 + h2) : '',
                                    kind: d.kind,
                                    label: d.label,
                                    groupId: d.groupId ? (h2 + h1) : ''
                                };
                            });
                        });
                    };
                    __cloak(navigator.mediaDevices.enumerateDevices, 'enumerateDevices');
                }
            } catch(e) {}
        })();
        """
    }
}
