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
    // v3.1: filter chips (nil = all types; "notLoggedIn" is separate)
    @State private var typeFilter: ProfileType? = nil
    @State private var onlyNotLoggedIn: Bool = false
    // v3.1: refresh-all progress
    @State private var isRefreshingAll: Bool = false
    // v3.1: duplicate exit-IP check
    @State private var showingProxyCheck: Bool = false
    @State private var isCheckingProxies: Bool = false
    @State private var proxyCheckGroups: [(ip: String, names: [String])] = []
    @State private var proxyCheckDead: [String] = []
    @State private var proxyCheckDone: Bool = false
    // v3.1: import a single profile from file
    @State private var showingImporter: Bool = false
    @State private var importMessage: String = ""
    @State private var showingImportMessage: Bool = false
    @State private var pendingImportURL: URL? = nil
    @State private var importPassword: String = ""
    @State private var showingImportPassword: Bool = false
    @State private var importPasswordMessage: String = "File này đã được mã hoá. Nhập mật khẩu để nhập profile."
    // v3.1: delete from the home grid (context menu)
    @State private var profileToDelete: Profile? = nil

    /// Profiles after the type / login-state chip filter, on top of the
    /// manager's own search/group/favourite filtering.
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
        return result
    }

    // 4 columns grid matching the screenshot (Image 1)
    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]
    
    public var body: some View {
        ZStack {
            // Background subtle gradient matching MultiBox
            Color(red: 0.94, green: 0.95, blue: 0.98)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Top Header Bar
                HStack(alignment: .center) {
                    HStack(spacing: 8) {
                        Image(systemName: "shippingbox.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color.blue, Color.cyan],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .padding(6)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .shadow(color: .black.opacity(0.05), radius: 3)
                        
                        Text("OCS Browser")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.black.opacity(0.85))
                    }
                    
                    Spacer()
                    
                    // Language & Log Buttons
                    HStack(spacing: 8) {
                        Button(action: {}) {
                            Text("English")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.black.opacity(0.75))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.white)
                                .clipShape(Capsule())
                                .shadow(color: .black.opacity(0.04), radius: 2)
                        }
                        
                        Button(action: { showingSettingsSheet = true }) {
                            Text("Cài đặt")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.black.opacity(0.75))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.white)
                                .clipShape(Capsule())
                                .shadow(color: .black.opacity(0.04), radius: 2)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                
                // Status subline
                HStack {
                    Text("\(manager.profiles.count) clone, \(manager.activeCount) đang hoạt động")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.gray)
                    Spacer()

                    // Quick batch add button
                    Button(action: { showingBatchSheet = true }) {
                        HStack(spacing: 4) {
                            Image(systemName: "square.stack.3d.up.fill")
                            Text("Tạo nhanh")
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.blue)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                // v3.1 action row: refresh all statuses, duplicate exit-IP
                // check, import one profile from a file.
                HStack(spacing: 8) {
                    Button(action: { refreshAllStatuses() }) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise")
                            Text(isRefreshingAll ? "Đang làm mới..." : "Làm mới trạng thái")
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.blue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.04), radius: 2)
                    }
                    .disabled(isRefreshingAll)

                    Button(action: { runProxyCheckAll() }) {
                        HStack(spacing: 4) {
                            Image(systemName: "network.badge.shield.half.filled")
                            Text(isCheckingProxies ? "Đang kiểm tra..." : "Kiểm tra tất cả proxy")
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.purple)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.04), radius: 2)
                    }
                    .disabled(isCheckingProxies)

                    Button(action: { showingImporter = true }) {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.arrow.down")
                            Text("Nhập profile")
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.green)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.04), radius: 2)
                    }

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                // v3.1 filter chips: by type + "not logged in to its main
                // service yet".
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip(title: "Tất cả", isActive: typeFilter == nil && !onlyNotLoggedIn) {
                            typeFilter = nil
                            onlyNotLoggedIn = false
                        }
                        ForEach(ProfileType.allCases, id: \.self) { type in
                            filterChip(title: type.displayName, isActive: typeFilter == type && !onlyNotLoggedIn) {
                                typeFilter = type
                                onlyNotLoggedIn = false
                            }
                        }
                        filterChip(title: "Chưa đăng nhập dịch vụ chính", isActive: onlyNotLoggedIn) {
                            typeFilter = nil
                            onlyNotLoggedIn = true
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 10)
                
                // Grid of Profiles (or the first-run empty state)
                ScrollView {
                    if manager.profiles.isEmpty {
                        VStack(spacing: 14) {
                            Image(systemName: "person.crop.rectangle.stack")
                                .font(.system(size: 52))
                                .foregroundColor(.gray.opacity(0.6))
                            Text("Chưa có profile nào")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.black.opacity(0.8))
                            Text("Mỗi profile có cookie, lịch sử và proxy riêng biệt hoàn toàn. Bấm tạo nhanh để bắt đầu ngay.")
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
                                    manager.batchCreateProfiles(prefix: "Muse", count: 20, group: "Muse AI", type: .claude)
                                }) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "bolt.fill")
                                        Text("1 chạm: Tạo 20 Muse mẫu (Muse 1 - 20)")
                                            .font(.system(size: 13, weight: .semibold))
                                    }
                                    .foregroundColor(Color(red: 0.05, green: 0.45, blue: 0.75))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(Color(red: 0.05, green: 0.45, blue: 0.75).opacity(0.08))
                                    .clipShape(Capsule())
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 70)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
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
                                    Button(action: { profileToEdit = profile }) {
                                        Label("Sửa profile", systemImage: "pencil")
                                    }
                                    Button(role: .destructive, action: { profileToDelete = profile }) {
                                        Label("Xoá profile", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 100) // Padding for floating + button
                    }
                }
            }
            
            // Floating Action Button (+) bottom center (Matching screenshot)
            VStack {
                Spacer()
                Button(action: { showingAddSheet = true }) {
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 58, height: 58)
                        .background(
                            LinearGradient(
                                colors: [Color(red: 0.45, green: 0.35, blue: 0.75), Color(red: 0.38, green: 0.28, blue: 0.68)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(Circle())
                        .shadow(color: Color.purple.opacity(0.4), radius: 8, x: 0, y: 4)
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

    // MARK: - v3.1 helpers

    private func filterChip(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isActive ? .white : .black.opacity(0.7))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isActive ? Color.blue : Color.white)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.04), radius: 2)
        }
    }

    private func refreshAllStatuses() {
        isRefreshingAll = true
        manager.refreshAllLoginStatuses()
        // Status reads are async cookie fetches; give them a moment.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            isRefreshingAll = false
        }
    }

    /// Tests every profile that HAS a proxy and groups the results by
    /// exit IP. Two or more profiles sharing one exit IP is the classic
    /// account-linking risk, so those groups are listed as warnings;
    /// dead proxies are listed separately.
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
            var byIp: [String: [String]] = [:]
            for (name, ip) in ipByProfile {
                byIp[ip, default: []].append(name)
            }
            proxyCheckGroups = byIp
                .map { (ip: $0.key, names: $0.value.sorted()) }
                .sorted { $0.names.count > $1.names.count }
            proxyCheckDead = dead.sorted()
            proxyCheckDone = true
            isCheckingProxies = false
        }
    }

    private var proxyCheckSheet: some View {
        NavigationView {
            List {
                if !proxyCheckDone {
                    Text("Đang kiểm tra proxy của từng profile...")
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

// Single Card View matching Image 1
public struct ProfileCardView: View {
    public let profile: Profile
    public let loginStatus: LoginStatus?
    public let onTap: () -> Void
    public let onLongPress: () -> Void

    /// Logged in = ANY main service has a live session cookie
    /// (Facebook/Google/YouTube/Claude/Zalo), not just Facebook.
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
            VStack(spacing: 6) {
                Spacer(minLength: 4)
                
                // OCS Logo Oval Badge matching Image 1 — v3.1: the type
                // icon sits inside the badge so the account kind is
                // visible at a glance.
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
                .frame(height: 38)

                // v3.1: type badge text (FB / Zalo / YTB / Claude / Gmail / Web)
                Text(profile.profileType.badgeText)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(profile.profileType.badgeColor)
                    .clipShape(Capsule())
                
                // Profile Name
                Text(profile.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.black.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                
                // Status dot from REAL cookies
                HStack(spacing: 4) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)

                    Text(statusText)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(statusColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                
                Spacer(minLength: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 118)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 5, x: 0, y: 2)
        }
        .buttonStyle(CardPressButtonStyle())
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                onLongPress()
            }
        )
    }
}

// Bouncy subtle press effect
struct CardPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}
