import SwiftUI
import UniformTypeIdentifiers

/// SwiftUI colour for each profile type (the model layer is
/// Foundation-only, so the colour mapping lives here in the views).
extension ProfileType {
    var badgeColor: Color {
        switch self {
        case .facebook: return Color(red: 0.09, green: 0.47, blue: 0.95)
        case .zalo: return Color(red: 0.0, green: 0.41, blue: 1.0)
        case .youtube: return Color(red: 0.92, green: 0.16, blue: 0.14)
        case .claude: return Color(red: 0.85, green: 0.47, blue: 0.34)
        case .google: return Color(red: 0.92, green: 0.26, blue: 0.21)
        case .web: return Color(red: 0.45, green: 0.48, blue: 0.55)
        }
    }
}

public struct GridView: View {
    @ObservedObject var manager: ProfileManager
    @Binding var activeProfileForBrowser: Profile?
    @Binding var showingAddSheet: Bool
    @Binding var showingBatchSheet: Bool
    @Binding var showingSettingsSheet: Bool
    @State private var profileToEdit: Profile? = nil
    // Layout mode: 2-column Pro Cards vs 4-column Compact Grid
    @State private var isProCardLayout: Bool = true
    // Search field visibility
    @State private var showingSearchField: Bool = false
    // Filter chips
    @State private var typeFilter: ProfileType? = nil
    @State private var onlyNotLoggedIn: Bool = false
    @State private var onlyWithProxy: Bool = false
    // Refresh & sync status
    @State private var isRefreshingAll: Bool = false
    @State private var isSyncingServer: Bool = false
    @State private var serverSyncMessage: String = ""
    @State private var showingServerSyncAlert: Bool = false
    // Duplicate exit-IP check
    @State private var showingProxyCheck: Bool = false
    @State private var isCheckingProxies: Bool = false
    @State private var proxyCheckGroups: [(ip: String, names: [String])] = []
    @State private var proxyCheckDead: [String] = []
    @State private var proxyCheckDone: Bool = false
    // Import
    @State private var showingImporter: Bool = false
    @State private var importMessage: String = ""
    @State private var showingImportMessage: Bool = false
    @State private var pendingImportURL: URL? = nil
    @State private var importPassword: String = ""
    @State private var showingImportPassword: Bool = false
    @State private var importPasswordMessage: String = "File này đã được mã hoá. Nhập mật khẩu để nhập profile."
    @State private var profileToDelete: Profile? = nil

    private var displayedProfiles: [Profile] {
        var result = manager.filteredProfiles
        if let typeFilter = typeFilter {
            result = result.filter { $0.profileType == typeFilter }
        }
        if onlyNotLoggedIn {
            result = result.filter { profile in
                guard let status = manager.loginStatuses[profile.id], status.checkedAt != nil else {
                    return true
                }
                return !(status.facebook || status.google || status.youtube || status.claude || status.zalo)
            }
        }
        if onlyWithProxy {
            result = result.filter { !$0.proxy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        return result
    }

    // 4-column compact grid
    private let compactColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    // 2-column rich pro cards
    private let proColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]
    
    public var body: some View {
        ZStack {
            // Modern subtle gradient background
            LinearGradient(
                colors: [Color(red: 0.94, green: 0.95, blue: 0.98), Color(red: 0.91, green: 0.93, blue: 0.97)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Top Header Bar (Single-line Chrome-inspired clean header)
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(LinearGradient(colors: [Color.blue, Color.purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 34, height: 34)
                                .shadow(color: Color.blue.opacity(0.25), radius: 3, x: 0, y: 2)
                            Image(systemName: "shield.checkered")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .fixedSize()
                        
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 5) {
                                Text("OCS Browser")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.15))
                                    .lineLimit(1)
                                    .fixedSize()
                                Text("v3.3")
                                    .font(.system(size: 9, weight: .heavy))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(LinearGradient(colors: [Color.blue, Color.purple], startPoint: .leading, endPoint: .trailing))
                                    .clipShape(Capsule())
                                    .fixedSize()
                            }
                            Text("Anti-Detect • Cách ly Profile")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.gray)
                                .lineLimit(1)
                        }
                    }
                    
                    Spacer(minLength: 4)
                    
                    // Server LAN Sync Pill
                    Button(action: { fastSyncServer() }) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(manager.settings.localServerIP.isEmpty ? Color.gray : Color.green)
                                .frame(width: 6, height: 6)
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 10))
                            Text(isSyncingServer ? "Sync..." : (manager.settings.localServerIP.isEmpty ? "LAN" : "Sync"))
                                .font(.system(size: 11, weight: .bold))
                                .lineLimit(1)
                        }
                        .foregroundColor(manager.settings.localServerIP.isEmpty ? .gray : .green)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.04), radius: 2)
                        .fixedSize()
                    }
                    .disabled(isSyncingServer)
                    
                    // Settings Button
                    Button(action: { showingSettingsSheet = true }) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 15))
                            .foregroundColor(Color(red: 0.2, green: 0.2, blue: 0.25))
                            .padding(8)
                            .background(Color.white)
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.04), radius: 2)
                    }
                    .fixedSize()
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                
                // Chrome-Style Capsule Search Bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.gray)
                    TextField(
                        "",
                        text: $manager.searchText,
                        prompt: Text("Tìm kiếm profile, proxy, ghi chú...").foregroundColor(.gray)
                    )
                    .font(.system(size: 14))
                    .foregroundColor(Color(red: 0.08, green: 0.08, blue: 0.12))
                    .tint(.blue)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    if !manager.searchText.isEmpty {
                        Button(action: { manager.searchText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.gray)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.05), radius: 4, x: 0, y: 2)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

                // Smart Stats & Horizontal Action Deck (zero wrapping)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        statPill(icon: "person.2.fill", title: "\(manager.profiles.count) Profile", color: .blue)
                        statPill(icon: "shield.fill", title: "Anti-Detect: Bật", color: .purple)
                        let proxyCount = manager.profiles.filter { !$0.proxy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
                        statPill(icon: "network", title: "\(proxyCount) Có Proxy", color: .green)
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button(action: { showingAddSheet = true }) {
                            HStack(spacing: 4) {
                                Image(systemName: "plus.circle.fill")
                                Text("Tạo 1")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .lineLimit(1)
                            .foregroundColor(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(LinearGradient(colors: [Color.blue, Color.cyan], startPoint: .leading, endPoint: .trailing))
                            .clipShape(Capsule())
                            .fixedSize()
                        }

                        Button(action: { showingBatchSheet = true }) {
                            HStack(spacing: 4) {
                                Image(systemName: "square.stack.3d.up.fill")
                                Text("Tạo nhiều")
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .foregroundColor(.blue)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.03), radius: 2)
                            .fixedSize()
                        }

                        Button(action: { runProxyCheckAll() }) {
                            HStack(spacing: 4) {
                                Image(systemName: "network.badge.shield.half.filled")
                                Text(isCheckingProxies ? "Đang check..." : "Check Proxy")
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .foregroundColor(.purple)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.03), radius: 2)
                            .fixedSize()
                        }
                        .disabled(isCheckingProxies)

                        Button(action: { withAnimation { isProCardLayout.toggle() } }) {
                            HStack(spacing: 4) {
                                Image(systemName: isProCardLayout ? "rectangle.grid.2x2.fill" : "square.grid.4x3.fill")
                                Text(isProCardLayout ? "Thẻ Pro" : "Lưới gọn")
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .foregroundColor(.black.opacity(0.75))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.03), radius: 2)
                            .fixedSize()
                        }

                        Button(action: { showingImporter = true }) {
                            HStack(spacing: 4) {
                                Image(systemName: "square.and.arrow.down")
                                Text("Nhập")
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .foregroundColor(.green)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.03), radius: 2)
                            .fixedSize()
                        }

                        Button(action: { refreshAllStatuses() }) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                Text(isRefreshingAll ? "..." : "Làm mới")
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .foregroundColor(.blue)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.03), radius: 2)
                            .fixedSize()
                        }
                        .disabled(isRefreshingAll)
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 8)

                // Filter Chips Row
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip(title: "Tất cả", icon: "square.grid.2x2", isActive: typeFilter == nil && !onlyNotLoggedIn && !onlyWithProxy) {
                            typeFilter = nil
                            onlyNotLoggedIn = false
                            onlyWithProxy = false
                        }
                        ForEach(ProfileType.allCases, id: \.self) { type in
                            filterChip(title: type.displayName, icon: type.iconName, isActive: typeFilter == type && !onlyNotLoggedIn && !onlyWithProxy) {
                                typeFilter = type
                                onlyNotLoggedIn = false
                                onlyWithProxy = false
                            }
                        }
                        filterChip(title: "Chưa ĐN", icon: "exclamationmark.circle", isActive: onlyNotLoggedIn) {
                            typeFilter = nil
                            onlyNotLoggedIn = true
                            onlyWithProxy = false
                        }
                        filterChip(title: "Có Proxy", icon: "network", isActive: onlyWithProxy) {
                            typeFilter = nil
                            onlyNotLoggedIn = false
                            onlyWithProxy = true
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 10)
                
                // Profiles Grid
                ScrollView {
                    if manager.profiles.isEmpty {
                        emptyStateView
                    } else {
                        if isProCardLayout {
                            // 2-Column Pro Anti-Detect Cards
                            LazyVGrid(columns: proColumns, spacing: 12) {
                                ForEach(displayedProfiles) { profile in
                                    ProProfileCardView(
                                        profile: profile,
                                        loginStatus: manager.loginStatuses[profile.id],
                                        onTap: {
                                            activeProfileForBrowser = profile
                                        },
                                        onLeakCheck: {
                                            let target = manager.openUrlInProfile(profile, url: "https://browserleaks.com/canvas")
                                            activeProfileForBrowser = target
                                        },
                                        onLongPress: {
                                            profileToEdit = profile
                                        }
                                    )
                                    .contextMenu {
                                        Button(action: {
                                            let target = manager.openUrlInProfile(profile, url: "https://browserleaks.com/canvas")
                                            activeProfileForBrowser = target
                                        }) {
                                            Label("Kiểm tra Fingerprint (BrowserLeaks)", systemImage: "shield.checkered")
                                        }
                                        Button(action: { profileToEdit = profile }) {
                                            Label("Sửa profile", systemImage: "pencil")
                                        }
                                        Button(action: {
                                            UIPasteboard.general.string = profile.proxy
                                        }) {
                                            Label("Sao chép Proxy", systemImage: "doc.on.doc")
                                        }
                                        Button(role: .destructive, action: { profileToDelete = profile }) {
                                            Label("Xoá profile", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 100)
                        } else {
                            // 4-Column Compact Grid
                            LazyVGrid(columns: compactColumns, spacing: 10) {
                                ForEach(displayedProfiles) { profile in
                                    ProfileCardView(
                                        profile: profile,
                                        loginStatus: manager.loginStatuses[profile.id],
                                        onTap: {
                                            activeProfileForBrowser = profile
                                        },
                                        onLongPress: {
                                            profileToEdit = profile
                                        }
                                    )
                                    .contextMenu {
                                        Button(action: {
                                            let target = manager.openUrlInProfile(profile, url: "https://browserleaks.com/canvas")
                                            activeProfileForBrowser = target
                                        }) {
                                            Label("Kiểm tra Fingerprint (BrowserLeaks)", systemImage: "shield.checkered")
                                        }
                                        Button(action: { profileToEdit = profile }) {
                                            Label("Sửa profile", systemImage: "pencil")
                                        }
                                        Button(role: .destructive, action: { profileToDelete = profile }) {
                                            Label("Xoá profile", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.bottom, 100)
                        }
                    }
                }
            }
            
            // Floating Action Button (+)
            VStack {
                Spacer()
                Button(action: { showingAddSheet = true }) {
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 58, height: 58)
                        .background(
                            LinearGradient(
                                colors: [Color(red: 0.25, green: 0.45, blue: 0.95), Color(red: 0.55, green: 0.25, blue: 0.85)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(Circle())
                        .shadow(color: Color.blue.opacity(0.35), radius: 8, x: 0, y: 4)
                }
                .padding(.bottom, 24)
            }
        }
        .sheet(item: $profileToEdit) { profile in
            ProfileDetailSheet(manager: manager, profile: profile)
        }
        .sheet(isPresented: $showingProxyCheck) {
            proxyCheckSheet
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.json, .data],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                attemptImport(url: url, password: nil)
            }
        }
        .alert(isPresented: $showingImportMessage) {
            Alert(title: Text("Nhập profile"), message: Text(importMessage), dismissButton: .default(Text("OK")))
        }
        .alert(isPresented: $showingServerSyncAlert) {
            Alert(title: Text("Đồng bộ Server LAN"), message: Text(serverSyncMessage), dismissButton: .default(Text("OK")))
        }
        .alert("Nhập mật khẩu file profile", isPresented: $showingImportPassword) {
            SecureField("Mật khẩu", text: $importPassword)
            Button("Huỷ", role: .cancel) {
                pendingImportURL = nil
                importPassword = ""
            }
            Button("Nhập") {
                if let url = pendingImportURL {
                    attemptImport(url: url, password: importPassword)
                }
                importPassword = ""
            }
        } message: {
            Text(importPasswordMessage)
        }
        .alert(isPresented: Binding(
            get: { profileToDelete != nil },
            set: { if !$0 { profileToDelete = nil } }
        )) {
            Alert(
                title: Text("Xoá profile \(profileToDelete?.name ?? "")?"),
                message: Text("Profile và toàn bộ kho dữ liệu riêng của nó (cookie, cache, phiên đăng nhập) sẽ bị xoá vĩnh viễn."),
                primaryButton: .destructive(Text("Xoá")) {
                    if let profile = profileToDelete {
                        manager.deleteProfile(profile)
                    }
                    profileToDelete = nil
                },
                secondaryButton: .cancel()
            )
        }
        .onAppear {
            manager.refreshAllLoginStatuses()
        }
    }

    // MARK: - Subviews & Helpers

    private var emptyStateView: some View {
        VStack(spacing: 14) {
            Image(systemName: "shield.slash")
                .font(.system(size: 52))
                .foregroundColor(.gray.opacity(0.6))
            Text("Chưa có profile nào")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.black.opacity(0.8))
            Text("Mỗi profile được cách ly kho cookie, bộ nhớ, proxy và dấu vân tay Anti-Detect riêng biệt hoàn toàn.")
                .font(.system(size: 13))
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Button(action: { showingAddSheet = true }) {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                            Text("Tạo 1 Profile")
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.blue)
                        .clipShape(Capsule())
                    }

                    Button(action: { showingBatchSheet = true }) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.stack.3d.up.fill")
                            Text("Tuỳ chọn tạo")
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.blue)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.blue.opacity(0.12))
                        .clipShape(Capsule())
                    }
                }

                Button(action: {
                    manager.batchCreateProfiles(prefix: "YTB", count: 10, group: "YouTube", type: .youtube)
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill")
                        Text("1 chạm: Tạo 10 YouTube mẫu (YTB 1 - 10)")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(Color.red)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.red.opacity(0.08))
                    .clipShape(Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }

    private func statPill(icon: String, title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10))
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundColor(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(color.opacity(0.1))
        .clipShape(Capsule())
        .fixedSize()
    }

    private func filterChip(title: String, icon: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(isActive ? .white : .black.opacity(0.75))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isActive ? Color.blue : Color.white)
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.03), radius: 2)
            .fixedSize()
        }
    }

    private func fastSyncServer() {
        guard !manager.settings.localServerIP.isEmpty else {
            showingSettingsSheet = true
            return
        }
        isSyncingServer = true
        manager.syncProfilesFromServer(ip: manager.settings.localServerIP) { result in
            isSyncingServer = false
            switch result {
            case .success(let count):
                serverSyncMessage = "Đã đồng bộ thành công \(count) profile từ server máy tính!"
                showingServerSyncAlert = true
            case .failure(let error):
                serverSyncMessage = "Lỗi kết nối Server LAN: \(error.localizedDescription)\nHãy bật server.bat trên máy tính và kiểm tra IP."
                showingServerSyncAlert = true
            }
        }
    }

    private func refreshAllStatuses() {
        isRefreshingAll = true
        manager.refreshAllLoginStatuses()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            isRefreshingAll = false
        }
    }

    private func runProxyCheckAll() {
        let targets = manager.profiles.filter { !$0.proxy.trimmingCharacters(in: .whitespaces).isEmpty }
        proxyCheckGroups = []
        proxyCheckDead = []
        proxyCheckDone = false
        showingProxyCheck = true
        guard !targets.isEmpty else {
            proxyCheckDone = true
            return
        }
        isCheckingProxies = true
        var ipByProfile: [String: String] = [:]
        var dead: [String] = []
        let group = DispatchGroup()
        let lock = NSLock()
        for profile in targets {
            group.enter()
            manager.testProxy(for: profile) { result in
                lock.lock()
                switch result {
                case .success(let ip): ipByProfile[profile.name] = ip
                case .failure: dead.append(profile.name)
                }
                lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) {
            isCheckingProxies = false
            proxyCheckDone = true
            var grouped: [String: [String]] = [:]
            for (name, ip) in ipByProfile {
                grouped[ip, default: []].append(name)
            }
            proxyCheckGroups = grouped.map { (ip: $0.key, names: $0.value) }
            proxyCheckDead = dead
        }
    }

    private var proxyCheckSheet: some View {
        NavigationView {
            List {
                if isCheckingProxies {
                    HStack {
                        ProgressView()
                            .padding(.trailing, 8)
                        Text("Đang kiểm tra kết nối qua proxy của từng profile...")
                    }
                } else if !proxyCheckDone {
                    Text("Bấm kiểm tra để bắt đầu.")
                        .foregroundColor(.gray)
                } else {
                    let duplicates = proxyCheckGroups.filter { $0.names.count > 1 }
                    if duplicates.isEmpty && proxyCheckDead.isEmpty {
                        Section(header: Text("Kết quả")) {
                            Text("Tốt: không có profile nào trùng IP thoát, không có proxy chết.")
                                .foregroundColor(.green)
                        }
                    }
                    if !duplicates.isEmpty {
                        Section(header: Text("⚠️ Trùng IP thoát (nguy cơ liên đới tài khoản)")) {
                            ForEach(duplicates, id: \.ip) { group in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("IP \(group.ip)")
                                        .font(.headline)
                                        .foregroundColor(.red)
                                    Text(group.names.joined(separator: ", "))
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }
                        }
                    }
                    let singles = proxyCheckGroups.filter { $0.names.count == 1 }
                    if !singles.isEmpty {
                        Section(header: Text("IP riêng (ổn)")) {
                            ForEach(singles, id: \.ip) { group in
                                HStack {
                                    Text(group.names.first ?? "")
                                    Spacer()
                                    Text(group.ip)
                                        .foregroundColor(.gray)
                                        .font(.footnote)
                                }
                            }
                        }
                    }
                    if !proxyCheckDead.isEmpty {
                        Section(header: Text("Proxy chết / không kết nối được")) {
                            ForEach(proxyCheckDead, id: \.self) { name in
                                Text(name)
                                    .foregroundColor(.red)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Kiểm tra tất cả proxy")
            .navigationBarItems(trailing: Button("Đóng") { showingProxyCheck = false })
        }
    }

    private func attemptImport(url: URL, password: String?) {
        manager.importProfile(from: url, password: password) { outcome in
            switch outcome {
            case .success:
                pendingImportURL = nil
                importMessage = "Đã nhập profile mới (kèm cookie) — xem ở cuối danh sách, tên có hậu tố (nhập)."
                showingImportMessage = true
            case .needsPassword:
                pendingImportURL = url
                importPasswordMessage = "File này đã được mã hoá. Nhập mật khẩu để nhập profile."
                showingImportPassword = true
            case .wrongPassword:
                pendingImportURL = url
                importPasswordMessage = "Sai mật khẩu — chưa nhập gì cả. Nhập lại mật khẩu đúng."
                showingImportPassword = true
            case .failure:
                importMessage = "Không đọc được file profile (hỏng hoặc sai định dạng)."
                showingImportMessage = true
            }
        }
    }
}

// MARK: - Pro Anti-Detect Profile Card (2 Columns)
public struct ProProfileCardView: View {
    public let profile: Profile
    public let loginStatus: LoginStatus?
    public let onTap: () -> Void
    public let onLeakCheck: () -> Void
    public let onLongPress: () -> Void

    private var anyLoggedIn: Bool {
        guard let status = loginStatus else { return false }
        return status.facebook || status.google || status.youtube || status.claude || status.zalo
    }

    private var statusColor: Color {
        guard let status = loginStatus, status.checkedAt != nil else { return .green }
        return anyLoggedIn ? .green : .orange
    }

    private var statusText: String {
        guard let status = loginStatus, status.checkedAt != nil else { return "Sẵn sàng" }
        return anyLoggedIn ? "Đã Đăng Nhập" : "Chưa Đăng Nhập"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // Header: Icon + Name + Status Dot
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(profile.profileType.badgeColor.opacity(0.15))
                        .frame(width: 32, height: 32)
                    Image(systemName: profile.profileType.iconName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(profile.profileType.badgeColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.15))
                        .lineLimit(1)
                    Text(profile.profileType.displayName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(profile.profileType.badgeColor)
                }
                Spacer()

                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
            }

            // Anti-Detect Fingerprint Badge
            HStack(spacing: 4) {
                Image(systemName: "shield.fill")
                    .font(.system(size: 9))
                    .foregroundColor(.purple)
                Text("#\(profile.antiDetectSeedHex) • \(profile.spoofedGpuRenderer.replacingOccurrences(of: "Apple ", with: ""))")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.purple)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.purple.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 6))

            // Proxy Info
            HStack(spacing: 4) {
                Image(systemName: "network")
                    .font(.system(size: 9))
                    .foregroundColor(.gray)
                Text(profile.proxy.isEmpty ? "IP Trực tiếp" : profile.proxy)
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }

            Spacer(minLength: 2)

            // Direct Action Buttons
            HStack(spacing: 6) {
                Button(action: onTap) {
                    HStack(spacing: 3) {
                        Image(systemName: "safari.fill")
                            .font(.system(size: 10))
                        Text("Mở")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background(LinearGradient(colors: [Color.blue, Color.blue.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Button(action: onLeakCheck) {
                    HStack(spacing: 2) {
                        Image(systemName: "checkerboard.shield")
                            .font(.system(size: 10))
                        Text("Leak")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(.purple)
                    .frame(width: 50, height: 28)
                    .background(Color.purple.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .frame(height: 148)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.04), radius: 5, x: 0, y: 2)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                onLongPress()
            }
        )
    }
}

// MARK: - 4-Column Compact Card
public struct ProfileCardView: View {
    public let profile: Profile
    public let loginStatus: LoginStatus?
    public let onTap: () -> Void
    public let onLongPress: () -> Void

    private var anyLoggedIn: Bool {
        guard let status = loginStatus else { return false }
        return status.facebook || status.google || status.youtube || status.claude || status.zalo
    }

    private var statusColor: Color {
        guard let status = loginStatus, status.checkedAt != nil else { return .green }
        return anyLoggedIn ? .green : .red
    }

    private var statusText: String {
        guard let status = loginStatus, status.checkedAt != nil else { return "Acti" }
        return anyLoggedIn ? "Đã ĐN" : "Chưa ĐN"
    }

    public var body: some View {
        Button(action: onTap) {
            VStack(spacing: 5) {
                Spacer(minLength: 4)
                
                ZStack {
                    Capsule()
                        .stroke(profile.profileType.badgeColor, lineWidth: 2)
                        .frame(width: 44, height: 28)
                    if profile.profileType == .claude || profile.profileType == .web {
                        Text("ocs")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(profile.profileType.badgeColor)
                    } else {
                        Image(systemName: profile.profileType.iconName)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(profile.profileType.badgeColor)
                    }
                }
                .frame(height: 36)

                Text(profile.profileType.badgeText)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(profile.profileType.badgeColor)
                    .clipShape(Capsule())
                
                Text(profile.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.black.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                
                HStack(spacing: 3) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)

                    Text(statusText)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(statusColor)
                        .lineLimit(1)
                }
                
                Spacer(minLength: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 118)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(CardPressButtonStyle())
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                onLongPress()
            }
        )
    }
}

struct CardPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}
