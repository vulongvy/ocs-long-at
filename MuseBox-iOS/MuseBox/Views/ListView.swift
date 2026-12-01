import SwiftUI

public struct ListView: View {
    @ObservedObject var manager: ProfileManager
    @Binding var activeProfileForBrowser: Profile?
    @Binding var showingAddSheet: Bool
    @Binding var showingSettingsSheet: Bool
    @State private var showingSearchField: Bool = false
    @State private var selectedGroupForDetail: String? = nil
    @State private var showAllProfilesDirectly: Bool = true
    
    // Quick services matching browser shortcuts
    let quickServices: [(name: String, domain: String, icon: String, color: Color, url: String)] = [
        ("Facebook", "m.facebook.com", "f.circle.fill", .blue, "https://m.facebook.com"),
        ("YouTube", "m.youtube.com", "play.rectangle.fill", .red, "https://m.youtube.com"),
        ("Zalo", "chat.zalo.me", "message.fill", .blue, "https://chat.zalo.me"),
        ("Gmail", "mail.google.com", "envelope.fill", .red, "https://mail.google.com"),
        ("Muse AI", "muse.ai", "waveform.circle.fill", .indigo, "https://muse.ai"),
        ("ChatGPT", "chatgpt.com", "brain.head.profile", .teal, "https://chatgpt.com")
    ]
    
    public var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.95, green: 0.96, blue: 0.98), Color(red: 0.91, green: 0.93, blue: 0.96)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Top Header Bar
                HStack(spacing: 12) {
                    // Settings icon
                    Button(action: { showingSettingsSheet = true }) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 16))
                            .foregroundColor(Color(red: 0.2, green: 0.2, blue: 0.25))
                            .frame(width: 36, height: 36)
                            .background(Color.white)
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.04), radius: 2)
                    }
                    
                    VStack(alignment: .leading, spacing: 1) {
                        Text("OCS Browser")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.15))
                        Text("Chế độ danh sách quản lý")
                            .font(.system(size: 10))
                            .foregroundColor(.gray)
                    }
                    
                    Spacer()
                    
                    // Action icons
                    HStack(spacing: 12) {
                        Button(action: {
                            manager.settings.viewMode = .grid
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "square.grid.2x2.fill")
                                Text("Lưới")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .foregroundColor(.blue)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.03), radius: 2)
                        }
                        
                        Button(action: { showingAddSheet = true }) {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 32, height: 32)
                                .background(LinearGradient(colors: [Color.blue, Color.cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .clipShape(Circle())
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                
                // Search field
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)
                        .font(.system(size: 13))
                    TextField(
                        "",
                        text: $manager.searchText,
                        prompt: Text("Tìm kiếm profile, proxy, ghi chú...").foregroundColor(.gray)
                    )
                        .font(.system(size: 13))
                        .foregroundColor(Color(red: 0.08, green: 0.08, blue: 0.12))
                        .tint(.blue)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    if !manager.searchText.isEmpty {
                        Button(action: { manager.searchText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                                .font(.system(size: 13))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                
                // Segmented Filter Tabs
                HStack(spacing: 8) {
                    FilterTabButton(
                        title: "Tất cả (\(manager.profiles.count))",
                        icon: "square.grid.2x2",
                        isSelected: manager.selectedFilterTab == .all,
                        action: { manager.selectedFilterTab = .all }
                    )
                    
                    FilterTabButton(
                        title: "Yêu thích",
                        icon: "star.fill",
                        isSelected: manager.selectedFilterTab == .favorites,
                        action: { manager.selectedFilterTab = .favorites }
                    )
                    
                    FilterTabButton(
                        title: "Đã ghim",
                        icon: "pin.fill",
                        isSelected: manager.selectedFilterTab == .pinned,
                        action: { manager.selectedFilterTab = .pinned }
                    )
                    
                    Spacer()

                    Button(action: { withAnimation { showAllProfilesDirectly.toggle() } }) {
                        Text(showAllProfilesDirectly ? "Xem Folder" : "Xem Hết")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.blue)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.blue.opacity(0.1))
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                
                ScrollView {
                    VStack(spacing: 12) {
                        if showAllProfilesDirectly {
                            // Direct Profiles List
                            if manager.filteredProfiles.isEmpty {
                                VStack(spacing: 8) {
                                    Image(systemName: "person.crop.rectangle.stack")
                                        .font(.system(size: 40))
                                        .foregroundColor(.gray.opacity(0.5))
                                    Text("Không tìm thấy profile nào")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.gray)
                                }
                                .padding(.top, 40)
                            } else {
                                VStack(spacing: 8) {
                                    ForEach(manager.filteredProfiles) { profile in
                                        profileListRow(profile)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.bottom, 24)
                            }
                        } else {
                            // Folder List View
                            VStack(spacing: 10) {
                                ForEach(manager.allGroups, id: \.self) { (group: String) in
                                    FolderRow(
                                        title: group,
                                        count: manager.countForGroup(group),
                                        color: .blue,
                                        onTap: { selectedGroupForDetail = group }
                                    )
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 24)
                        }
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

    private func profileListRow(_ profile: Profile) -> some View {
        HStack(spacing: 10) {
            // Service Icon
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(profile.profileType.badgeColor.opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: profile.profileType.iconName)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(profile.profileType.badgeColor)
            }

            // Info
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(profile.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.15))
                    Text(profile.profileType.badgeText)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(profile.profileType.badgeColor)
                        .clipShape(Capsule())
                }

                HStack(spacing: 6) {
                    // Anti-detect seed tag
                    Text("#\(profile.antiDetectSeedHex)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(.purple)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.purple.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 4))

                    // Proxy or Direct
                    Text(profile.proxy.isEmpty ? "IP Trực tiếp" : profile.proxy)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.gray)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Action Buttons
            HStack(spacing: 6) {
                Button(action: {
                    let target = manager.openUrlInProfile(profile, url: "https://browserleaks.com/canvas")
                    activeProfileForBrowser = target
                }) {
                    Text("Leak")
                        .font(.system(size: 11, weight: .bold))
                        .lineLimit(1)
                        .foregroundColor(.purple)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.purple.opacity(0.12))
                        .clipShape(Capsule())
                        .fixedSize()
                }

                Button(action: {
                    activeProfileForBrowser = profile
                }) {
                    Text("Mở")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.blue)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.03), radius: 3, x: 0, y: 1)
    }
}

struct FolderSelection: Identifiable {
    var id: String { name }
    let name: String
}

struct FilterTabButton: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .bold : .medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundColor(isSelected ? .white : .black.opacity(0.75))
            .background(isSelected ? Color.blue : Color.white)
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.02), radius: 2)
        }
    }
}

struct FolderRow: View {
    let title: String
    let count: Int
    let color: Color
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 20))
                    .foregroundColor(color)
                    .frame(width: 32, height: 32)
                
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.black.opacity(0.85))
                
                Spacer()
                
                HStack(spacing: 6) {
                    Text("\(count) profile")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                    
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.gray.opacity(0.5))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.02), radius: 3)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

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
                    Text("Chưa có profile nào trong nhóm này.")
                        .foregroundColor(.gray)
                } else {
                    ForEach(groupProfiles) { profile in
                        HStack {
                            Image(systemName: profile.profileType.iconName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(profile.profileType.badgeColor)
                                .frame(width: 28, height: 28)
                                .background(profile.profileType.badgeColor.opacity(0.12))
                                .clipShape(Circle())
                            VStack(alignment: .leading, spacing: 3) {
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
                                    Text("#\(profile.antiDetectSeedHex)")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundColor(.purple)
                                }
                                Text("Proxy: \(profile.proxy.isEmpty ? "Trực tiếp" : profile.proxy)")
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
