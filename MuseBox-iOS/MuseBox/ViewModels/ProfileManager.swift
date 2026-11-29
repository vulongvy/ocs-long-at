import Foundation
import WebKit
import SwiftUI
import Combine

@MainActor
public class ProfileManager: ObservableObject {
    @Published public var profiles: [Profile] = []
    @Published public var selectedProfile: Profile? = nil
    @Published public var settings: AppSettings = .default
    @Published public var searchText: String = ""
    @Published public var selectedFilterTab: FilterTab = .all
    @Published public var selectedGroup: String? = nil
    
    public enum FilterTab: String, CaseIterable {
        case all = "Tất cả"
        case favorites = "Thích"
        case pinned = "Ghim"
    }
    
    private let saveKey = "ocs_long_at_profiles_v2"
    private let settingsKey = "ocs_long_at_settings_v2"
    private var dataStoreCache: [UUID: WKWebsiteDataStore] = [:]
    
    public init() {
        loadSettings()
        loadProfiles()
        
        if profiles.isEmpty {
            createDefaultProfiles(count: 24)
        }
    }
    
    // MARK: - Data Store Isolation
    
    public func websiteDataStore(for profile: Profile) -> WKWebsiteDataStore {
        if #available(iOS 17.0, *) {
            return WKWebsiteDataStore(forIdentifier: profile.id)
        } else {
            if let cached = dataStoreCache[profile.id] {
                return cached
            }
            let store = WKWebsiteDataStore.nonPersistent()
            dataStoreCache[profile.id] = store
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
        }
        
        // Also clear browsing history for this profile
        clearHistory(for: profile.id)
    }
    
    // MARK: - Dedicated Local History per Profile
    
    public func logHistory(profileId: UUID, url: String, title: String) {
        guard let index = profiles.firstIndex(where: { $0.id == profileId }) else { return }
        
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
    
    private func createDefaultProfiles(count: Int) {
        for i in 1...count {
            let grp = i <= 16 ? "Muse AI" : (i <= 20 ? "Facebook" : "YouTube")
            profiles.append(
                Profile(
                    name: "Muse \(i)",
                    group: grp,
                    status: .active,
                    fbLoggedIn: i <= 16,
                    history: [
                        HistoryItem(title: "Khởi tạo \(grp)", url: grp == "Facebook" ? "https://m.facebook.com" : (grp == "YouTube" ? "https://m.youtube.com" : "https://muse.ai"))
                    ]
                )
            )
        }
        saveProfiles()
    }
}
