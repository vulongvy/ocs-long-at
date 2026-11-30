import SwiftUI

public struct ListView: View {
    @ObservedObject var manager: ProfileManager
    @Binding var activeProfileForBrowser: Profile?
    @Binding var showingAddSheet: Bool
    @Binding var showingSettingsSheet: Bool
    @State private var showingSearchField: Bool = false
    @State private var selectedGroupForDetail: String? = nil
    
    // Quick services matching screenshot 2
    let quickServices: [(name: String, domain: String, icon: String, color: Color, url: String)] = [
        ("Muse AI", "muse.ai", "waveform.circle.fill", .indigo, "https://muse.ai"),
        ("Facebook", "www.facebook.com", "f.circle.fill", .blue, "https://m.facebook.com"),
        ("YouTube", "www.youtube.com", "play.rectangle.fill", .red, "https://m.youtube.com"),
        ("Zalo", "chat.zalo.me", "message.fill", .blue, "https://chat.zalo.me"),
        ("Messenger", "www.messenger.com", "bubble.middle.bottom.fill", .blue, "https://www.messenger.com"),
        ("ChatGPT", "chatgpt.com", "brain.head.profile", .teal, "https://chatgpt.com")
    ]
    
    public var body: some View {
        ZStack {
            Color(red: 0.96, green: 0.96, blue: 0.98)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Top Header Bar
                HStack(spacing: 12) {
                    // Settings icon (orange style)
                    Button(action: { showingSettingsSheet = true }) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 20))
                            .foregroundColor(.orange)
                            .frame(width: 36, height: 36)
                            .background(Color.orange.opacity(0.1))
                            .clipShape(Circle())
                    }
                    
                    Text("Go Mobile")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.black.opacity(0.85))
                    
                    Spacer()
                    
                    // Action icons
                    HStack(spacing: 16) {
                        Button(action: {
                            manager.settings.viewMode = .grid
                        }) {
                            Image(systemName: "square.grid.2x2")
                                .font(.system(size: 19))
                                .foregroundColor(.orange)
                        }
                        
                        Button(action: {
                            withAnimation {
                                showingSearchField.toggle()
                            }
                        }) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 19))
                                .foregroundColor(.orange)
                        }
                        
                        Button(action: { showingAddSheet = true }) {
                            Image(systemName: "plus")
                                .font(.system(size: 22, weight: .medium))
                                .foregroundColor(.orange)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                
                // Search field if opened
                if showingSearchField {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                        TextField("Tìm kiếm profile, website...", text: $manager.searchText)
                            .autocapitalization(.none)
                        if !manager.searchText.isEmpty {
                            Button(action: { manager.searchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    .padding(10)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
                
                // Segmented Filter Tabs
                HStack(spacing: 10) {
                    FilterTabButton(
                        title: "Tất cả",
                        icon: "square.grid.2x2",
                        isSelected: manager.selectedFilterTab == .all,
                        action: { manager.selectedFilterTab = .all }
                    )
                    
                    FilterTabButton(
                        title: "Thích",
                        icon: "star",
                        isSelected: manager.selectedFilterTab == .favorites,
                        action: { manager.selectedFilterTab = .favorites }
                    )
                    
                    FilterTabButton(
                        title: "Ghim",
                        icon: "pin",
                        isSelected: manager.selectedFilterTab == .pinned,
                        action: { manager.selectedFilterTab = .pinned }
                    )
                    
                    Spacer()
                    
                    Image(systemName: "line.3.horizontal.decrease")
                        .foregroundColor(.orange)
                        .font(.system(size: 18))
                        .padding(.trailing, 4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                
                ScrollView {
                    VStack(spacing: 14) {
                        // Card with Quick Bookmarks / Profiles
                        VStack(spacing: 0) {
                            ForEach(Array(quickServices.enumerated()), id: \.offset) { index, item in
                                QuickServiceRow(
                                    name: item.name,
                                    domain: item.domain,
                                    icon: item.icon,
                                    color: item.color,
                                    onTap: {
                                        // Pick first available profile or selected profile, update target URL
                                        if let profile = manager.profiles.first {
                                            var updated = profile
                                            updated.lastVisitedUrl = item.url
                                            manager.updateProfile(updated)
                                            activeProfileForBrowser = updated
                                        }
                                    }
                                )
                                
                                if index < quickServices.count - 1 {
                                    Divider()
                                        .padding(.leading, 56)
                                }
                            }
                        }
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal, 16)
                        .shadow(color: .black.opacity(0.03), radius: 4)
                        
                        // Folder List (Matching Image 2)
                        VStack(spacing: 10) {
                            // v3: counts are REAL profile counts per group.
                            // The old build hardcoded fake numbers (16/8/12/20/18...)
                            // even when there were zero profiles.
                            FolderRow(
                                title: "Muse AI",
                                count: manager.countForGroup("Muse AI"),
                                color: .orange,
                                onTap: { selectedGroupForDetail = "Muse AI" }
                            )

                            FolderRow(
                                title: "Facebook",
                                count: manager.countForGroup("Facebook"),
                                color: .blue,
                                onTap: { selectedGroupForDetail = "Facebook" }
                            )

                            FolderRow(
                                title: "YouTube",
                                count: manager.countForGroup("YouTube"),
                                color: .red,
                                onTap: { selectedGroupForDetail = "YouTube" }
                            )

                            FolderRow(
                                title: "Gmail",
                                count: manager.countForGroup("Gmail"),
                                color: .red,
                                onTap: { selectedGroupForDetail = "Gmail" }
                            )

                            FolderRow(
                                title: "AI",
                                count: manager.countForGroup("AI"),
                                color: .indigo,
                                onTap: { selectedGroupForDetail = "AI" }
                            )

                            FolderRow(
                                title: "Công cụ",
                                count: manager.countForGroup("Công cụ"),
                                color: .gray,
                                onTap: { selectedGroupForDetail = "Công cụ" }
                            )

                            FolderRow(
                                title: "Mạng xã hội",
                                count: manager.countForGroup("Mạng xã hội"),
                                color: .blue,
                                onTap: { selectedGroupForDetail = "Mạng xã hội" }
                            )
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                    .padding(.top, 6)
                }
            }
        }
        .sheet(item: Binding<FolderSelection?>(
            get: { selectedGroupForDetail.map { FolderSelection(name: $0) } },
            set: { selectedGroupForDetail = $0?.name }
        )) { selection in
            FolderProfilesSheet(
                groupName: selection.name,
                manager: manager,
                activeProfileForBrowser: $activeProfileForBrowser
            )
        }
    }
}

struct FolderSelection: Identifiable {
    var id: String { name }
    let name: String
}

// Filter Tab Button
struct FilterTabButton: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundColor(isSelected ? .black : .gray)
            .background(isSelected ? Color.black.opacity(0.08) : Color.clear)
            .clipShape(Capsule())
        }
    }
}

// Quick Service Row
struct QuickServiceRow: View {
    let name: String
    let domain: String
    let icon: String
    let color: Color
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(color)
                    .frame(width: 36, height: 36)
                    .background(color.opacity(0.12))
                    .clipShape(Circle())
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.black.opacity(0.85))
                    Text(domain)
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                }
                
                Spacer()
                
                Image(systemName: "pin.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.orange.opacity(0.8))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// Folder Row
struct FolderRow: View {
    let title: String
    let count: Int
    let color: Color
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: "folder")
                    .font(.system(size: 20))
                    .foregroundColor(color)
                    .frame(width: 32, height: 32)
                
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.black.opacity(0.85))
                
                Spacer()
                
                HStack(spacing: 6) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12))
                        .foregroundColor(.gray.opacity(0.7))
                    
                    Text("\(count)")
                        .font(.system(size: 13))
                        .foregroundColor(.gray)
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.gray.opacity(0.6))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.02), radius: 3)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// Sheet displaying profiles inside a specific folder
struct FolderProfilesSheet: View {
    let groupName: String
    @ObservedObject var manager: ProfileManager
    @Binding var activeProfileForBrowser: Profile?
    @Environment(\.dismiss) var dismiss
    
    var groupProfiles: [Profile] {
        manager.profiles.filter { $0.group == groupName }
    }
    
    var body: some View {
        NavigationView {
            List {
                if groupProfiles.isEmpty {
                    Text("Chưa có profile nào trong nhóm này. Hãy bấm tạo thêm.")
                        .foregroundColor(.gray)
                } else {
                    ForEach(groupProfiles) { profile in
                        HStack {
                            // v3.1: type icon + badge for the row
                            Image(systemName: profile.profileType.iconName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(profile.profileType.badgeColor)
                                .frame(width: 28, height: 28)
                                .background(profile.profileType.badgeColor.opacity(0.12))
                                .clipShape(Circle())
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(profile.name)
                                        .font(.headline)
                                    Text(profile.profileType.badgeText)
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(profile.profileType.badgeColor)
                                        .clipShape(Capsule())
                                }
                                Text("Lần cuối: \(profile.lastVisitedUrl)")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                            Spacer()
                            Button("Mở") {
                                activeProfileForBrowser = profile
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .navigationTitle("Nhóm: \(groupName)")
            .navigationBarItems(trailing: Button("Đóng") { dismiss() })
        }
    }
}
