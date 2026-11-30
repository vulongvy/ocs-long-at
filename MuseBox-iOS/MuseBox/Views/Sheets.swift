import SwiftUI
import UniformTypeIdentifiers
import WebKit
import LocalAuthentication

// MARK: - Profile History Sheet
public struct ProfileHistorySheet: View {
    @ObservedObject var manager: ProfileManager
    public let profile: Profile
    @Environment(\.dismiss) var dismiss
    public let onSelectUrl: (String) -> Void

    /// Freshest copy so single-item deletes update the list instantly.
    private var liveHistory: [HistoryItem] {
        manager.profiles.first(where: { $0.id == profile.id })?.history ?? profile.history
    }

    public var body: some View {
        NavigationView {
            List {
                if liveHistory.isEmpty {
                    Text("Chưa có lịch sử duyệt web nào cho \(profile.name).")
                        .foregroundColor(.gray)
                        .padding()
                } else {
                    ForEach(liveHistory) { item in
                        Button(action: {
                            onSelectUrl(item.url)
                            dismiss()
                        }) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(item.url)
                                    .font(.caption)
                                    .foregroundColor(.blue)
                                    .lineLimit(1)
                                Text(item.visitedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2)
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    // v3.1 CRUD: every entry can be deleted on its own
                    // (identified by its stable id), not only "clear all".
                    .onDelete { offsets in
                        for index in offsets {
                            manager.removeHistoryItem(profileId: profile.id, itemId: liveHistory[index].id)
                        }
                    }
                }
            }
            .navigationTitle("Lịch sử: \(profile.name)")
            .navigationBarItems(
                leading: Button("Xoá hết") {
                    manager.clearHistory(for: profile.id)
                }
                .foregroundColor(.red)
                .disabled(liveHistory.isEmpty),
                trailing: Button("Đóng") { dismiss() }
            )
        }
    }
}

// MARK: - Profile Bookmarks Sheet (v3.1)
public struct ProfileBookmarksSheet: View {
    @ObservedObject var manager: ProfileManager
    public let profile: Profile
    @Environment(\.dismiss) var dismiss
    public let onSelectUrl: (String) -> Void

    /// Always read the freshest copy so swipe-to-delete updates instantly.
    private var liveBookmarks: [WebBookmark] {
        manager.profiles.first(where: { $0.id == profile.id })?.bookmarks ?? profile.bookmarks
    }

    // v3.1 CRUD: bookmarks can be RENAMED, not only created/deleted.
    @State private var bookmarkToRename: WebBookmark? = nil
    @State private var renameText: String = ""

    public var body: some View {
        NavigationView {
            List {
                if liveBookmarks.isEmpty {
                    Text("Chưa có trang nào được lưu cho \(profile.name). Mở trình duyệt, vào trang cần lưu rồi bấm ngôi sao trên thanh công cụ.")
                        .foregroundColor(.gray)
                        .padding()
                } else {
                    ForEach(liveBookmarks) { bookmark in
                        Button(action: {
                            onSelectUrl(bookmark.url)
                            dismiss()
                        }) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(bookmark.title)
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(bookmark.url)
                                    .font(.caption)
                                    .foregroundColor(.blue)
                                    .lineLimit(1)
                                Text(bookmark.createdAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2)
                                    .foregroundColor(.gray)
                            }
                        }
                        .contextMenu {
                            Button(action: {
                                renameText = bookmark.title
                                bookmarkToRename = bookmark
                            }) {
                                Label("Đổi tên", systemImage: "pencil")
                            }
                            Button(role: .destructive, action: {
                                manager.removeBookmark(profileId: profile.id, bookmarkId: bookmark.id)
                            }) {
                                Label("Xoá", systemImage: "trash")
                            }
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            manager.removeBookmark(profileId: profile.id, bookmarkId: liveBookmarks[index].id)
                        }
                    }
                }
            }
            .navigationTitle("Trang đã lưu: \(profile.name)")
            .navigationBarItems(trailing: Button("Đóng") { dismiss() })
            .alert("Đổi tên trang đã lưu", isPresented: Binding(
                get: { bookmarkToRename != nil },
                set: { if !$0 { bookmarkToRename = nil } }
            )) {
                TextField("Tên mới", text: $renameText)
                Button("Huỷ", role: .cancel) { bookmarkToRename = nil }
                Button("Lưu") {
                    if let bookmark = bookmarkToRename {
                        manager.renameBookmark(profileId: profile.id, bookmarkId: bookmark.id, newTitle: renameText)
                    }
                    bookmarkToRename = nil
                }
            } message: {
                Text("Nhấn giữ một trang đã lưu để mở menu Đổi tên / Xoá.")
            }
        }
    }
}

// MARK: - Cookie Manager Sheet (v3.1)
//
// Per-profile cookie administration: lists the cookies of THIS profile's
// own store grouped by domain, can delete one domain's cookies (the fix
// for a stuck login) or wipe them all. Other profiles are untouched —
// each store is separate.
public struct ProfileCookieManagerSheet: View {
    @ObservedObject var manager: ProfileManager
    public let profile: Profile
    public let onChanged: () -> Void
    @Environment(\.dismiss) var dismiss
    @State private var cookiesByDomain: [(domain: String, cookies: [HTTPCookie])] = []
    @State private var isLoading: Bool = true
    @State private var showingClearAllConfirm: Bool = false

    private var cookieStore: WKHTTPCookieStore {
        manager.websiteDataStore(for: profile).httpCookieStore
    }

    public var body: some View {
        NavigationView {
            List {
                if isLoading {
                    Text("Đang đọc cookie của \(profile.name)...")
                        .foregroundColor(.gray)
                } else if cookiesByDomain.isEmpty {
                    Text("Profile này chưa có cookie nào.")
                        .foregroundColor(.gray)
                } else {
                    ForEach(cookiesByDomain, id: \.domain) { group in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.domain)
                                    .font(.headline)
                                Text("\(group.cookies.count) cookie")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                            Spacer()
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            deleteDomain(cookiesByDomain[index])
                        }
                    }
                }
            }
            .navigationTitle("Cookie: \(profile.name)")
            .navigationBarItems(
                leading: Button("Xoá sạch cookie") { showingClearAllConfirm = true }
                    .foregroundColor(.red)
                    .disabled(cookiesByDomain.isEmpty),
                trailing: Button("Đóng") { dismiss() }
            )
            .alert(isPresented: $showingClearAllConfirm) {
                Alert(
                    title: Text("Xoá sạch cookie của profile này?"),
                    message: Text("Mọi phiên đăng nhập của \(profile.name) sẽ văng. Profile khác không bị ảnh hưởng."),
                    primaryButton: .destructive(Text("Xoá sạch")) { clearAllCookies() },
                    secondaryButton: .cancel()
                )
            }
            .onAppear { reload() }
        }
    }

    private func reload() {
        isLoading = true
        cookieStore.getAllCookies { cookies in
            let grouped = Dictionary(grouping: cookies, by: { $0.domain })
            let sorted = grouped
                .map { (domain: $0.key, cookies: $0.value) }
                .sorted { $0.domain < $1.domain }
            DispatchQueue.main.async {
                cookiesByDomain = sorted
                isLoading = false
            }
        }
    }

    private func deleteDomain(_ group: (domain: String, cookies: [HTTPCookie])) {
        let groupDispatch = DispatchGroup()
        for cookie in group.cookies {
            groupDispatch.enter()
            cookieStore.delete(cookie) { groupDispatch.leave() }
        }
        groupDispatch.notify(queue: .main) {
            reload()
            onChanged()
        }
    }

    private func clearAllCookies() {
        let all = cookiesByDomain.flatMap { $0.cookies }
        let groupDispatch = DispatchGroup()
        for cookie in all {
            groupDispatch.enter()
            cookieStore.delete(cookie) { groupDispatch.leave() }
        }
        groupDispatch.notify(queue: .main) {
            reload()
            onChanged()
        }
    }
}

// MARK: - Backup & Restore Sheet
public struct BackupRestoreSheet: View {
    @ObservedObject var manager: ProfileManager
    @Environment(\.dismiss) var dismiss
    @State private var showingExportShareSheet: Bool = false
    @State private var exportFileURL: URL? = nil
    @State private var showingFileImporter: Bool = false
    @State private var statusAlertMessage: String = ""
    @State private var showingStatusAlert: Bool = false
    // v3.1: optional password protection for the exported file
    @State private var usePassword: Bool = false
    @State private var exportPassword: String = ""
    @State private var isWorking: Bool = false
    // v3.1: restore of an encrypted file asks for its password
    @State private var pendingRestoreURL: URL? = nil
    @State private var restorePassword: String = ""
    @State private var showingRestorePassword: Bool = false
    @State private var restorePasswordMessage: String = "File này đã được mã hoá. Nhập mật khẩu để phục hồi."
    // v3.1: per-profile folder export
    @State private var exportFolderURL: URL? = nil
    @State private var showingFolderShare: Bool = false

    private var activePassword: String? {
        usePassword && !exportPassword.isEmpty ? exportPassword : nil
    }

    public var body: some View {
        NavigationView {
            Form {
                Section(
                    header: Text("1. Sao lưu dữ liệu (Backup)"),
                    footer: Text("File backup gồm: profile + cấu hình + proxy + tab + lịch sử + bookmark + COOKIE ĐĂNG NHẬP (đọc từ kho dữ liệu của từng profile). Cái KHÔNG xuất được bằng API chính thống của iOS chỉ là localStorage/IndexedDB của trang web — đa số dịch vụ (Facebook/YouTube/Google) giữ được đăng nhập sau khi phục hồi; dịch vụ lưu phiên ở localStorage (Zalo Web, có thể cả Muse) có thể bắt đăng nhập lại. File backup chứa cookie sống = chìa khoá phiên: giữ file như giữ mật khẩu, nên đặt mật khẩu cho file.")
                ) {
                    Toggle("Đặt mật khẩu cho file backup (AES-GCM)", isOn: $usePassword)
                    if usePassword {
                        SecureField("Mật khẩu file backup", text: $exportPassword)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                    }

                    Button(action: { runExport() }) {
                        Label(isWorking ? "Đang xuất..." : "Xuất File Sao Lưu", systemImage: "arrow.down.doc.fill")
                            .foregroundColor(.blue)
                    }
                    .disabled(isWorking)

                    Button(action: { runPerProfileExport() }) {
                        Label("Xuất từng profile thành file riêng", systemImage: "folder.badge.plus")
                            .foregroundColor(.blue)
                    }
                    .disabled(isWorking)
                }

                Section(
                    header: Text("2. Phục hồi dữ liệu (Restore)"),
                    footer: Text("Chọn file sao lưu (.json hoặc .ocsbackup đã mã hoá). Cookie trong file được nạp vào kho của từng profile TRƯỚC khi mở trình duyệt, nên mở profile sau phục hồi là đã có phiên đăng nhập. File backup của bản cũ (v2/v3, không có cookie) vẫn nạp được — các field mới nhận giá trị mặc định.")
                ) {
                    Button(action: {
                        showingFileImporter = true
                    }) {
                        Label("Nạp File Phục Hồi", systemImage: "arrow.up.doc.fill")
                            .foregroundColor(.green)
                    }
                    .disabled(isWorking)
                    // Password prompt for encrypted backups lives on THIS
                    // button so it does not collide with the status alert
                    // attached to the NavigationView.
                    .alert("Nhập mật khẩu file backup", isPresented: $showingRestorePassword) {
                        SecureField("Mật khẩu", text: $restorePassword)
                        Button("Huỷ", role: .cancel) {
                            pendingRestoreURL = nil
                            restorePassword = ""
                        }
                        Button("Phục hồi") {
                            if let url = pendingRestoreURL {
                                attemptRestore(url: url, password: restorePassword)
                            }
                            restorePassword = ""
                        }
                    } message: {
                        Text(restorePasswordMessage)
                    }
                }

                Section(header: Text("Thông tin lưu trữ cục bộ (Local Storage)")) {
                    HStack {
                        Text("Mô hình dữ liệu")
                        Spacer()
                        Text("100% Offline Local")
                            .foregroundColor(.gray)
                    }
                    HStack {
                        Text("Tổng Profile")
                        Spacer()
                        Text("\(manager.profiles.count)")
                            .foregroundColor(.blue)
                    }
                }
            }
            .navigationTitle("Sao Lưu & Phục Hồi")
            .navigationBarItems(trailing: Button("Xong") { dismiss() })
            .sheet(isPresented: $showingExportShareSheet) {
                if let url = exportFileURL {
                    ShareSheet(activityItems: [url])
                }
            }
            .sheet(isPresented: $showingFolderShare) {
                if let url = exportFolderURL {
                    ShareSheet(activityItems: [url])
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.json, .data],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let selectedURL = urls.first {
                        attemptRestore(url: selectedURL, password: nil)
                    }
                case .failure(let error):
                    statusAlertMessage = "Lỗi chọn file: \(error.localizedDescription)"
                    showingStatusAlert = true
                }
            }
            .alert(isPresented: $showingStatusAlert) {
                Alert(title: Text("Thông báo"), message: Text(statusAlertMessage), dismissButton: .default(Text("OK")))
            }
        }
    }

    private func runExport() {
        isWorking = true
        manager.exportBackup(password: activePassword) { url in
            isWorking = false
            if let url = url {
                exportFileURL = url
                showingExportShareSheet = true
            } else {
                statusAlertMessage = "Không thể tạo file sao lưu."
                showingStatusAlert = true
            }
        }
    }

    /// Writes one file per profile into Documents/OCS-Backup-<timestamp>/
    /// and shares the whole FOLDER, so each profile travels as its own
    /// file named after the profile.
    private func runPerProfileExport() {
        isWorking = true
        manager.exportEachProfileToFolder(password: activePassword) { folder in
            isWorking = false
            if let folder = folder {
                exportFolderURL = folder
                showingFolderShare = true
            } else {
                statusAlertMessage = "Không thể tạo thư mục sao lưu."
                showingStatusAlert = true
            }
        }
    }

    private func attemptRestore(url: URL, password: String?) {
        isWorking = true
        manager.restoreBackup(from: url, password: password) { outcome in
            isWorking = false
            switch outcome {
            case .success:
                pendingRestoreURL = nil
                statusAlertMessage = "Phục hồi thành công \(manager.profiles.count) profiles (kèm cookie đăng nhập)!"
                showingStatusAlert = true
            case .needsPassword:
                pendingRestoreURL = url
                restorePasswordMessage = "File này đã được mã hoá. Nhập mật khẩu để phục hồi."
                showingRestorePassword = true
            case .wrongPassword:
                pendingRestoreURL = url
                restorePasswordMessage = "Sai mật khẩu — chưa nạp gì cả. Nhập lại mật khẩu đúng của file."
                showingRestorePassword = true
            case .failure:
                statusAlertMessage = "Lỗi khi đọc file sao lưu (file hỏng hoặc không đúng định dạng)."
                showingStatusAlert = true
            }
        }
    }
}

// MARK: - Hidden Google account reader (v3.1, best-effort/heuristic)
//
// Loads https://myaccount.google.com/ in a hidden WKWebView that uses the
// PROFILE'S OWN data store, then hands the rendered page text back so the
// caller can scan it for the signed-in account's email address.
//
// IMPORTANT: this is screen-scraping of a web page, NOT an official Google
// API. If the user is not signed in, the page redirects to the sign-in
// screen (no email in the text). If Google redesigns the page, the email
// may move or disappear and this reader will report "not found".
struct GoogleAccountEmailReader: UIViewRepresentable {
    let manager: ProfileManager
    let profile: Profile
    let onResult: (String?) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = manager.websiteDataStore(for: profile)
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        // Same Safari UA fallback rule as the visible browser tabs.
        webView.customUserAgent = profile.userAgent.isEmpty
            ? manager.settings.defaultUserAgent
            : profile.userAgent
        if let url = URL(string: "https://myaccount.google.com/") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onResult: onResult)
    }

    class Coordinator: NSObject, WKNavigationDelegate {
        let onResult: (String?) -> Void
        private var fired = false

        init(onResult: @escaping (String?) -> Void) {
            self.onResult = onResult
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !fired else { return }
            fired = true
            // Give the page a moment to render its account header before
            // reading the text (the page is heavily script-driven).
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                webView.evaluateJavaScript("document.body ? document.body.innerText : ''") { result, _ in
                    self.onResult(result as? String)
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            guard !fired else { return }
            fired = true
            onResult(nil)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            guard !fired else { return }
            fired = true
            onResult(nil)
        }
    }
}

// ShareSheet UIActivityViewController wrapper
struct ShareSheet: UIViewControllerRepresentable {
    var activityItems: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Profile Detail Sheet
public struct ProfileDetailSheet: View {
    @ObservedObject var manager: ProfileManager
    @State var profile: Profile
    @Environment(\.dismiss) var dismiss
    @State private var proxyTestResult: String = ""
    @State private var isTestingProxy: Bool = false
    @State private var showingHistorySheet: Bool = false
    @State private var showingBookmarksSheet: Bool = false
    @State private var googleEmailResult: String = ""
    @State private var isReadingGoogleEmail: Bool = false
    @State private var showEmailReader: Bool = false
    // v3.1 data section (per-profile store evidence)
    @State private var cookieCount: Int? = nil
    @State private var dataRecordLines: [String] = []
    @State private var showingCookieManager: Bool = false
    @State private var showingClearAllConfirm: Bool = false
    // v3.1 single-profile export
    @State private var exportPasswordEnabled: Bool = false
    @State private var exportPassword: String = ""
    @State private var isExportingProfile: Bool = false
    @State private var exportProfileURL: URL? = nil
    @State private var showingExportProfileShare: Bool = false
    @State private var showingQuickOpenShare: Bool = false
    // v3.1 delete profile from inside the detail sheet
    @State private var showingDeleteProfileConfirm: Bool = false

    /// Freshest copy of this profile from the manager (history/bookmarks/
    /// tabs live there, the @State copy above is the editable form state).
    private var liveProfile: Profile {
        manager.profiles.first(where: { $0.id == profile.id }) ?? profile
    }

    /// Changing the type after creation: updates the stored type; the
    /// group only follows when it still equals the OLD type's suggested
    /// group (a hand-edited group is left alone).
    private var typeBinding: Binding<ProfileType> {
        Binding(
            get: { profile.profileType },
            set: { newType in
                let oldSuggestedGroup = profile.profileType.groupName
                profile.type = newType.rawValue
                if profile.group == oldSuggestedGroup || profile.group.isEmpty {
                    profile.group = newType.groupName
                }
            }
        )
    }

    /// Deep link that opens THIS profile directly: ocsbrowser://profile/<uuid>
    private var quickOpenURL: URL {
        URL(string: "ocsbrowser://profile/\(profile.id.uuidString)")!
    }

    public var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Tên")) {
                    TextField("Tên", text: $profile.name)
                }

                Section(
                    header: Text("Loại tài khoản"),
                    footer: Text("Đổi loại sẽ cập nhật huy hiệu trên thẻ profile. Nhóm chỉ tự đổi theo khi nhóm hiện tại vẫn là nhóm gợi ý của loại cũ.")
                ) {
                    ProfileTypePickerGrid(selectedType: typeBinding)
                }

                Section(
                    header: Text("Trang chủ của profile"),
                    footer: Text("Để trống = dùng trang chủ theo loại tài khoản (\(profile.profileType.homePage)). Trang này dùng cho tab đầu tiên và nút Trang chủ.")
                ) {
                    TextField("https://... (để trống = theo loại)", text: $profile.homePageOverride)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }

                Section(
                    header: Text("Proxy riêng của profile"),
                    footer: Text("Proxy áp thật vào trình duyệt của profile này (WKWebsiteDataStore.proxyConfigurations, iOS 17+). Loại proxy: HTTP = CONNECT thường, HTTPS = CONNECT bọc TLS tới proxy, SOCKS5 = giao thức SOCKS v5. Nếu chuỗi proxy dán vào có tiền tố scheme (vd \"socks5://...\") thì tiền tố đó thắng lựa chọn loại ở đây. Đổi proxy xong cần mở lại trình duyệt để có hiệu lực. Proxy hỏng = không lướt được, app KHÔNG tự chạy thẳng để tránh lộ IP thật.")
                ) {
                    TextField("host:port hoặc user:pass@host:port", text: $profile.proxy)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)

                    ProxyTypePicker(proxyType: $profile.proxyType)

                    Button(action: { runProxyTest() }) {
                        HStack {
                            Image(systemName: "network")
                            Text(isTestingProxy ? "Đang kiểm tra..." : "Kiểm tra proxy (xem IP thoát)")
                        }
                    }
                    .disabled(isTestingProxy)

                    if !proxyTestResult.isEmpty {
                        Text(proxyTestResult)
                            .font(.footnote)
                            .foregroundColor(.gray)
                    }
                }

                Section(
                    header: Text("Trạng thái đăng nhập (đọc từ cookie thật)"),
                    footer: Text("Trạng thái được đọc trực tiếp từ cookie trong kho dữ liệu riêng của profile — không còn công tắc bật tay. Riêng Muse/Muse là suy đoán theo tên cookie chứa \"session\" nên có thể không tuyệt đối.")
                ) {
                    if let status = manager.loginStatuses[profile.id] {
                        // v3.1: the profile's own type service comes first;
                        // web/google profiles just show the full list.
                        ForEach(Array(orderedLoginRows(status: status).enumerated()), id: \.offset) { _, row in
                            loginRow(title: row.0, loggedIn: row.1)
                        }
                    } else {
                        Text("Chưa kiểm tra")
                            .foregroundColor(.gray)
                    }

                    Button(action: { manager.refreshLoginStatus(for: profile) }) {
                        HStack {
                            Image(systemName: "arrow.clockwise")
                            Text("Làm mới trạng thái")
                        }
                    }
                }

                Section(
                    header: Text("Dữ liệu duyệt web của profile"),
                    footer: Text("Bấm vào một mục trong Lịch sử / Trang đã lưu sẽ mở trang đó trong một tab mới của profile này.")
                ) {
                    Button(action: { showingHistorySheet = true }) {
                        HStack {
                            Image(systemName: "clock.arrow.circlepath")
                            Text("Lịch sử duyệt web")
                            Spacer()
                            Text("\(liveProfile.history.count)")
                                .foregroundColor(.gray)
                        }
                    }

                    Button(action: { showingBookmarksSheet = true }) {
                        HStack {
                            Image(systemName: "star.fill")
                                .foregroundColor(.orange)
                            Text("Trang đã lưu (Yêu thích)")
                            Spacer()
                            Text("\(liveProfile.bookmarks.count)")
                                .foregroundColor(.gray)
                        }
                    }
                }

                Section(
                    header: Text("Kho dữ liệu riêng của profile"),
                    footer: Text("Mỗi profile có một kho dữ liệu WebKit riêng, định danh bằng UUID của chính profile (WKWebsiteDataStore(forIdentifier:)). Profile này không đọc được cookie/cache/localStorage của profile khác. Số liệu dưới đây đọc trực tiếp từ kho của profile này.")
                ) {
                    HStack {
                        Text("Định danh kho (store)")
                        Spacer()
                        Text(String(profile.id.uuidString.prefix(8)) + "…")
                            .font(.footnote.monospaced())
                            .foregroundColor(.gray)
                    }
                    HStack {
                        Text("Số cookie hiện có")
                        Spacer()
                        Text(cookieCount.map { "\($0)" } ?? "…")
                            .foregroundColor(.gray)
                    }
                    ForEach(dataRecordLines, id: \.self) { line in
                        HStack {
                            Text(line)
                                .font(.footnote)
                            Spacer()
                        }
                    }
                    HStack {
                        Text("File đã lưu của profile (PDF/ảnh trang)")
                        Spacer()
                        Text("\(manager.savedFilesCount(for: profile.id)) file")
                            .foregroundColor(.gray)
                    }

                    Button(action: { showingCookieManager = true }) {
                        HStack {
                            Image(systemName: "list.bullet.rectangle")
                            Text("Quản lý cookie theo domain")
                        }
                    }

                    Button(action: {
                        manager.clearCacheOnly(for: liveProfile) {
                            loadDataStats()
                        }
                    }) {
                        HStack {
                            Image(systemName: "eraser")
                            Text("Xoá cache (giữ cookie, giữ đăng nhập)")
                        }
                    }

                    Button(role: .destructive, action: { showingClearAllConfirm = true }) {
                        HStack {
                            Image(systemName: "trash")
                            Text("Xoá toàn bộ dữ liệu web của profile")
                        }
                    }
                }

                Section(
                    header: Text("Đọc tài khoản Google (thử nghiệm)"),
                    footer: Text("Cách đọc: mở trang myaccount.google.com bằng chính kho dữ liệu của profile rồi dò địa chỉ email trong nội dung trang. Đây là dò theo giao diện trang (heuristic), KHÔNG phải API chính thức của Google — Google đổi giao diện là có thể không đọc được.")
                ) {
                    Button(action: { startReadingGoogleEmail() }) {
                        HStack {
                            Image(systemName: "envelope.badge")
                            Text(isReadingGoogleEmail ? "Đang đọc..." : "Đọc tài khoản Google")
                        }
                    }
                    .disabled(isReadingGoogleEmail)

                    if !googleEmailResult.isEmpty {
                        Text(googleEmailResult)
                            .font(.footnote)
                            .foregroundColor(.gray)
                    }

                    if showEmailReader {
                        GoogleAccountEmailReader(manager: manager, profile: liveProfile) { pageText in
                            finishReadingGoogleEmail(pageText: pageText)
                        }
                        .frame(width: 1, height: 1)
                        .opacity(0.01)
                    }
                }

                Section(header: Text("Tiện ích của profile")) {
                    Toggle("Chặn quảng cáo (bộ lọc WebKit)", isOn: $profile.adBlockEnabled)
                    Toggle("Chế độ tối (chích CSS)", isOn: $profile.darkModeEnabled)
                    Toggle("Chế độ Desktop (UA macOS + giao diện desktop)", isOn: $profile.desktopMode)
                    Toggle("Tự xoá cache khi đóng trình duyệt (giữ cookie)", isOn: $profile.autoClearCache)
                    Stepper(value: $profile.pageZoom, in: 0.5...2.0, step: 0.1) {
                        HStack {
                            Text("Zoom trang")
                            Spacer()
                            Text("\(Int(profile.pageZoom * 100))%")
                                .foregroundColor(.gray)
                        }
                    }
                    TextField("User-Agent riêng (để trống = mặc định)", text: $profile.userAgent)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }

                Section(header: Text("Ghi chú")) {
                    TextField("Ghi chú nội bộ...", text: $profile.notes)
                }

                Section(
                    header: Text("Chia sẻ / nhân bản / xuất profile"),
                    footer: Text("Nhân bản và xuất chỉ gồm CẤU HÌNH (loại, nhóm, proxy, UA, tiện ích) — riêng file xuất có kèm cookie của profile. KHÔNG có cách nào copy phiên đăng nhập sang profile khác bằng nhân bản: iOS giữ mỗi kho dữ liệu độc lập theo UUID. Muốn mang cả đăng nhập đi nơi khác thì dùng Xuất profile này (có cookie) rồi Nhập profile từ file ở màn hình chính.")
                ) {
                    Button(action: { showingQuickOpenShare = true }) {
                        HStack {
                            Image(systemName: "link.badge.plus")
                            Text("Tạo lối tắt mở nhanh profile này")
                        }
                    }

                    Button(action: {
                        manager.duplicateProfile(from: liveProfile)
                        dismiss()
                    }) {
                        HStack {
                            Image(systemName: "plus.square.on.square")
                            Text("Nhân bản cấu hình profile")
                        }
                    }

                    Toggle("Đặt mật khẩu cho file xuất", isOn: $exportPasswordEnabled)
                    if exportPasswordEnabled {
                        SecureField("Mật khẩu file xuất", text: $exportPassword)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                    }
                    Button(action: { exportThisProfile() }) {
                        HStack {
                            Image(systemName: "square.and.arrow.up")
                            Text(isExportingProfile ? "Đang xuất..." : "Xuất profile này (kèm cookie)")
                        }
                    }
                    .disabled(isExportingProfile)
                }

                Section(header: Text("Vùng nguy hiểm")) {
                    Button(role: .destructive, action: { showingDeleteProfileConfirm = true }) {
                        HStack {
                            Image(systemName: "trash.fill")
                            Text("Xoá profile này")
                        }
                    }
                    // Alert attached to THIS button (a different view than
                    // the clear-all alert on the NavigationView) — stacking
                    // two .alert modifiers on one view is unreliable.
                    .alert(isPresented: $showingDeleteProfileConfirm) {
                        Alert(
                            title: Text("Xoá profile \(profile.name)?"),
                            message: Text("Profile và toàn bộ kho dữ liệu riêng của nó (cookie, cache, phiên đăng nhập) sẽ bị xoá vĩnh viễn. Không khôi phục được nếu chưa sao lưu."),
                            primaryButton: .destructive(Text("Xoá profile")) {
                                manager.deleteProfile(liveProfile)
                                dismiss()
                            },
                            secondaryButton: .cancel()
                        )
                    }
                }
            }
            .navigationTitle(profile.name)
            .navigationBarItems(
                leading: Button("Đóng") { dismiss() },
                trailing: Button("Lưu") {
                    manager.updateProfile(profile)
                    manager.refreshLoginStatus(for: profile)
                    dismiss()
                }
                .font(.headline)
            )
            .onAppear {
                manager.refreshLoginStatus(for: profile)
                loadDataStats()
            }
            .sheet(isPresented: $showingCookieManager) {
                ProfileCookieManagerSheet(manager: manager, profile: liveProfile) {
                    loadDataStats()
                    manager.refreshLoginStatus(for: profile)
                }
            }
            .sheet(isPresented: $showingExportProfileShare) {
                if let url = exportProfileURL {
                    ShareSheet(activityItems: [url])
                }
            }
            .sheet(isPresented: $showingQuickOpenShare) {
                // Shares the ocsbrowser://profile/<uuid> link. iOS does not
                // let an app add a Home Screen icon by itself — the user
                // adds it via Shortcuts / Add to Home Screen (see
                // KIEM-CHUNG.md).
                ShareSheet(activityItems: [quickOpenURL])
            }
            .alert(isPresented: $showingClearAllConfirm) {
                Alert(
                    title: Text("Xoá toàn bộ dữ liệu web?"),
                    message: Text("Cookie, cache, localStorage của \(profile.name) sẽ bị xoá sạch — profile sẽ văng đăng nhập ở mọi trang. Lịch sử/bookmark trong app vẫn giữ."),
                    primaryButton: .destructive(Text("Xoá hết")) {
                        Task {
                            await manager.clearData(for: liveProfile)
                            loadDataStats()
                            manager.refreshLoginStatus(for: profile)
                        }
                    },
                    secondaryButton: .cancel()
                )
            }

            // v3.1: picking a history/bookmark entry opens it in a NEW tab
            // of this profile (ProfileManager.addTab mechanism) — it is
            // there the next time the profile's browser is opened.
            .sheet(isPresented: $showingHistorySheet) {
                ProfileHistorySheet(manager: manager, profile: liveProfile) { url in
                    manager.addTab(to: profile.id, url: url)
                }
            }
            .sheet(isPresented: $showingBookmarksSheet) {
                ProfileBookmarksSheet(manager: manager, profile: liveProfile) { url in
                    manager.addTab(to: profile.id, url: url)
                }
            }
        }
    }

    /// Login rows ordered so the service matching the profile's type is
    /// shown first. Web/Google profiles show the plain full list.
    private func orderedLoginRows(status: LoginStatus) -> [(String, Bool)] {
        let all: [(ProfileType, String, Bool)] = [
            (.facebook, "Facebook", status.facebook),
            (.google, "Google / Gmail", status.google),
            (.youtube, "YouTube", status.youtube),
            (.zalo, "Zalo (suy đoán)", status.zalo),
            (.claude, "Claude / Muse (suy đoán)", status.claude)
        ]
        let primaryType = profile.profileType
        if primaryType == .web || primaryType == .google {
            return all.map { ($0.1, $0.2) }
        }
        let primary = all.filter { $0.0 == primaryType }
        let rest = all.filter { $0.0 != primaryType }
        return (primary + rest).map { ($0.1, $0.2) }
    }

    // MARK: Google account email (best-effort, heuristic)

    private func startReadingGoogleEmail() {
        googleEmailResult = ""
        isReadingGoogleEmail = true
        showEmailReader = true
    }

    private func finishReadingGoogleEmail(pageText: String?) {
        isReadingGoogleEmail = false
        showEmailReader = false
        if let email = extractEmail(from: pageText) {
            googleEmailResult = "Tài khoản Google của profile này: \(email)"
        } else {
            googleEmailResult = "Không đọc được — có thể chưa đăng nhập Google trong profile này."
        }
    }

    /// Finds the first email address in a block of page text. This is a
    /// plain text scan of what myaccount.google.com renders — not an
    /// official API — so it can stop working when Google changes the page.
    private func extractEmail(from text: String?) -> String? {
        guard let text = text, !text.isEmpty else { return nil }
        let pattern = "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let matchRange = Range(match.range, in: text) else { return nil }
        return String(text[matchRange])
    }

    private func loginRow(title: String, loggedIn: Bool) -> some View {
        HStack {
            Circle()
                .fill(loggedIn ? Color.green : Color.red)
                .frame(width: 8, height: 8)
            Text(title)
            Spacer()
            Text(loggedIn ? "Đã đăng nhập" : "Chưa đăng nhập")
                .foregroundColor(loggedIn ? .green : .red)
                .font(.footnote)
                .fontWeight(.semibold)
        }
    }

    // MARK: Per-profile store stats (visible isolation evidence)

    /// Reads THIS profile's own store only: cookie count via
    /// httpCookieStore.getAllCookies, and data-record counts per website
    /// data type via fetchDataRecords. (WebKit exposes no public
    /// per-store disk-usage API, so record counts are what can be shown.)
    private func loadDataStats() {
        let store = manager.websiteDataStore(for: liveProfile)
        store.httpCookieStore.getAllCookies { cookies in
            DispatchQueue.main.async {
                cookieCount = cookies.count
            }
        }
        store.fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { records in
            var counts: [String: Int] = [:]
            for record in records {
                for type in record.dataTypes {
                    counts[type, default: 0] += 1
                }
            }
            let lines = counts.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value) bản ghi" }
            DispatchQueue.main.async {
                dataRecordLines = lines
            }
        }
    }

    private func exportThisProfile() {
        isExportingProfile = true
        let password = exportPasswordEnabled && !exportPassword.isEmpty ? exportPassword : nil
        manager.exportSingleProfile(liveProfile, password: password) { url in
            isExportingProfile = false
            if let url = url {
                exportProfileURL = url
                showingExportProfileShare = true
            }
        }
    }

    private func runProxyTest() {
        // Test with the proxy currently typed in the form, even before saving.
        isTestingProxy = true
        proxyTestResult = ""
        manager.testProxy(for: profile) { result in
            isTestingProxy = false
            switch result {
            case .success(let ip):
                proxyTestResult = profile.proxy.isEmpty
                    ? "IP trực tiếp của máy (profile chưa đặt proxy): \(ip)"
                    : "IP thoát qua proxy: \(ip)"
            case .failure(let error):
                proxyTestResult = "Lỗi: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Profile Type Picker Grid (v3.1, shared by Add + Batch sheets)
struct ProfileTypePickerGrid: View {
    @Binding var selectedType: ProfileType

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(ProfileType.allCases, id: \.self) { type in
                Button(action: { selectedType = type }) {
                    VStack(spacing: 6) {
                        Image(systemName: type.iconName)
                            .font(.system(size: 20))
                            .foregroundColor(type.badgeColor)
                        Text(type.displayName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(type.badgeColor.opacity(selectedType == type ? 0.20 : 0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(selectedType == type ? type.badgeColor : Color.clear, lineWidth: 2)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Proxy Type Picker (v3.1, shared)
struct ProxyTypePicker: View {
    @Binding var proxyType: String

    var body: some View {
        Picker("Loại proxy", selection: $proxyType) {
            Text("HTTP").tag("http")
            Text("HTTPS").tag("https")
            Text("SOCKS5").tag("socks5")
        }
        .pickerStyle(.segmented)
    }
}

// MARK: - Add Single Profile Sheet
public struct AddProfileSheet: View {
    @ObservedObject var manager: ProfileManager
    @Environment(\.dismiss) var dismiss

    // v3.1: STEP 1 of the flow is picking the account type.
    @State private var selectedType: ProfileType = .claude
    @State private var name: String = ""
    @State private var group: String = ""
    @State private var proxy: String = ""
    @State private var proxyType: String = "http"
    @State private var notes: String = ""
    // Last auto-filled values, so switching type only overwrites fields
    // the user has NOT hand-edited yet.
    @State private var lastSuggestedName: String = ""
    @State private var lastSuggestedGroup: String = ""

    private func suggestedName(for type: ProfileType) -> String {
        let count = manager.profiles.filter { $0.profileType == type }.count
        return "\(type.namePrefix) \(count + 1)"
    }

    private func applyType(_ type: ProfileType, force: Bool = false) {
        if force || name.isEmpty || name == lastSuggestedName {
            name = suggestedName(for: type)
            lastSuggestedName = name
        }
        if force || group.isEmpty || group == lastSuggestedGroup {
            group = type.groupName
            lastSuggestedGroup = group
        }
    }

    public var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Bước 1: Chọn loại tài khoản")) {
                    ProfileTypePickerGrid(selectedType: $selectedType)
                }

                Section(header: Text("Bước 2: Thông tin Profile"), footer: Text("Tên và nhóm được gợi ý theo loại tài khoản — sửa tay thoải mái. Tab đầu tiên của profile sẽ mở trang chủ của loại đã chọn (\(selectedType.homePage)).")) {
                    TextField("Tên Profile", text: $name)
                    TextField("Nhóm", text: $group)
                }

                Section(header: Text("Proxy riêng (Tùy chọn)"), footer: Text("Nếu chuỗi proxy có tiền tố http://, https:// hoặc socks5:// thì tiền tố đó thắng lựa chọn loại proxy bên dưới.")) {
                    TextField("host:port hoặc user:pass@host:port", text: $proxy)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    ProxyTypePicker(proxyType: $proxyType)
                }

                Section(header: Text("Ghi chú")) {
                    TextField("Ghi chú nội bộ...", text: $notes)
                }
            }
            .navigationTitle("Tạo Profile Mới")
            .navigationBarItems(
                leading: Button("Hủy") { dismiss() },
                trailing: Button("Tạo") {
                    manager.addProfile(name: name, group: group, proxy: proxy, proxyType: proxyType, notes: notes, type: selectedType)
                    dismiss()
                }
                .font(.headline)
            )
            .onAppear { applyType(selectedType, force: true) }
            .onChange(of: selectedType) { newType in applyType(newType) }
        }
    }
}

// MARK: - Batch Create Sheet
public struct BatchCreateSheet: View {
    @ObservedObject var manager: ProfileManager
    @Environment(\.dismiss) var dismiss

    // v3.1: type is picked FIRST here too; prefix/group follow the type
    // until the user hand-edits them.
    @State private var selectedType: ProfileType = .claude
    @State private var prefix: String = ""
    @State private var count: Int = 10
    @State private var group: String = ""
    @State private var lastSuggestedPrefix: String = ""
    @State private var lastSuggestedGroup: String = ""
    // v3.1: pasted proxy list — profile i gets line i (empty when the
    // list runs out); one shared proxy type for the whole batch.
    @State private var proxyListText: String = ""
    @State private var batchProxyType: String = "http"

    private var parsedProxies: [String] {
        proxyListText
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private func applyType(_ type: ProfileType, force: Bool = false) {
        if force || prefix.isEmpty || prefix == lastSuggestedPrefix {
            prefix = type.namePrefix
            lastSuggestedPrefix = prefix
        }
        if force || group.isEmpty || group == lastSuggestedGroup {
            group = type.groupName
            lastSuggestedGroup = group
        }
    }

    public var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Bước 1: Chọn loại tài khoản")) {
                    ProfileTypePickerGrid(selectedType: $selectedType)
                }

                Section(header: Text("Bước 2: Tạo nhanh nhiều profile"), footer: Text("Mỗi profile tạo ra đều thuộc loại đã chọn và tab đầu tiên mở trang chủ của loại đó (\(selectedType.homePage)).")) {
                    TextField("Tiền tố tên (theo loại đã chọn)", text: $prefix)
                    Stepper(value: $count, in: 1...50) {
                        HStack {
                            Text("Số lượng profile:")
                            Spacer()
                            Text("\(count)")
                                .fontWeight(.bold)
                                .foregroundColor(.blue)
                        }
                    }
                    TextField("Nhóm", text: $group)
                }

                Section(
                    header: Text("Danh sách proxy (tuỳ chọn)"),
                    footer: Text("Dán mỗi dòng 1 proxy. Profile thứ i nhận proxy ở dòng thứ i; hết dòng thì các profile còn lại để trống proxy. Đã nhận diện \(parsedProxies.count) proxy. Nếu từng dòng có tiền tố scheme (http://, socks5://...) thì tiền tố thắng loại chung bên dưới.")
                ) {
                    ProxyTypePicker(proxyType: $batchProxyType)
                    TextEditor(text: $proxyListText)
                        .frame(minHeight: 110)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .font(.footnote.monospaced())
                }
            }
            .navigationTitle("Tạo nhanh nhiều Clone")
            .navigationBarItems(
                leading: Button("Hủy") { dismiss() },
                trailing: Button("Tạo \(count) Profile") {
                    manager.batchCreateProfiles(prefix: prefix, count: count, group: group, type: selectedType, proxies: parsedProxies, proxyType: batchProxyType)
                    dismiss()
                }
                .font(.headline)
            )
            .onAppear { applyType(selectedType, force: true) }
            .onChange(of: selectedType) { newType in applyType(newType) }
        }
    }
}

// MARK: - App lock helper (v3.1, LocalAuthentication)
//
// One place for the Face ID / Touch ID / passcode gate. Uses
// .deviceOwnerAuthentication so biometrics fall back to the device
// passcode automatically. When the device cannot do either (no passcode
// set), the lock is treated as unavailable and ContentView lets the user
// in (and Settings shows a note) instead of locking them out forever.
public enum AppLockHelper {
    public static func isAuthenticationAvailable() -> Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    public static func authenticate(reason: String, completion: @escaping (Bool) -> Void) {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // Not available -> do not lock the owner out of their own app.
            completion(true)
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
            DispatchQueue.main.async {
                completion(success)
            }
        }
    }
}

// MARK: - Global App Settings Sheet
public struct SettingsSheet: View {
    @ObservedObject var manager: ProfileManager
    @Environment(\.dismiss) var dismiss
    @State private var showingBackupSheet: Bool = false
    // Full reset needs TWO confirmations; a single alert walks stage
    // 1 -> 2 (stacking two .alert modifiers on one view is unreliable).
    @State private var resetConfirmStage: Int = 0
    @State private var isTestingServer: Bool = false
    @State private var serverStatusMessage: String = ""
    @State private var serverStatusOk: Bool = false
    @State private var isSyncingServer: Bool = false

    public var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Giao diện mặc định")) {
                    Picker("Chế độ hiển thị", selection: $manager.settings.viewMode) {
                        Text("MultiBox Lưới").tag(AppSettings.ViewMode.grid)
                        Text("Go Mobile Danh sách").tag(AppSettings.ViewMode.list)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }

                Section(
                    header: Text("Tìm kiếm"),
                    footer: Text("Áp dụng khi gõ từ khoá (không phải URL) vào thanh địa chỉ trong trình duyệt.")
                ) {
                    Picker("Máy tìm kiếm mặc định", selection: $manager.settings.searchEngine) {
                        Text("Google").tag("google")
                        Text("DuckDuckGo").tag("duckduckgo")
                        Text("Bing").tag("bing")
                    }
                    .pickerStyle(.segmented)
                }

                Section(
                    header: Text("Bảo mật"),
                    footer: Text(AppLockHelper.isAuthenticationAvailable()
                        ? "Bật: mỗi lần mở app (và quay lại từ nền) phải xác thực Face ID / Touch ID / mã máy mới vào được."
                        : "Máy này chưa đặt mã khoá/Face ID nên tính năng khoá app không khả dụng — bật cũng sẽ tự vô hiệu.")
                ) {
                    Toggle("Khoá app bằng Face ID / mã máy", isOn: $manager.settings.lockAppWithBiometrics)
                        .disabled(!AppLockHelper.isAuthenticationAvailable())
                }

                Section(header: Text("Dữ liệu")) {
                    Button(action: { showingBackupSheet = true }) {
                        HStack {
                            Image(systemName: "externaldrive.fill")
                            Text("Sao lưu & Phục hồi")
                            Spacer()
                            Text("\(manager.profiles.count) profile")
                                .foregroundColor(.gray)
                        }
                    }
                }

                Section(
                    header: Text("Cập nhật qua Server Local (Không cần build IPA)"),
                    footer: Text("Bật file server.bat trên máy tính cùng WiFi. Nhập IP máy tính (vd: 192.168.1.15:3000) để cập nhật giao diện Live tức thì hoặc đồng bộ dữ liệu.")
                ) {
                    HStack {
                        Image(systemName: "laptopcomputer.and.iphone")
                            .foregroundColor(.blue)
                        TextField("IP máy tính (vd: 192.168.1.15:3000)", text: $manager.settings.localServerIP)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .foregroundColor(Color(red: 0.08, green: 0.08, blue: 0.12))
                    }

                    Button(action: { testServer() }) {
                        HStack {
                            Image(systemName: "network")
                            Text(isTestingServer ? "Đang kết nối..." : "Kiểm tra kết nối Server")
                        }
                    }
                    .disabled(isTestingServer || manager.settings.localServerIP.isEmpty)

                    if !serverStatusMessage.isEmpty {
                        Text(serverStatusMessage)
                            .font(.footnote)
                            .foregroundColor(serverStatusOk ? .green : .red)
                    }

                    Toggle("Chế độ Live Web từ Server", isOn: $manager.settings.useLiveServerMode)

                    Button(action: { syncServer() }) {
                        HStack {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Text(isSyncingServer ? "Đang đồng bộ..." : "Đồng bộ Profile từ Server")
                        }
                    }
                    .disabled(isSyncingServer || manager.settings.localServerIP.isEmpty)
                }

                Section(header: Text("Thông tin ứng dụng")) {
                    HStack {
                        Text("Thương hiệu")
                        Spacer()
                        Text("OCS Browser")
                            .fontWeight(.bold)
                            .foregroundColor(.blue)
                    }
                    HStack {
                        Text("Phiên bản")
                        Spacer()
                        Text("3.1.0 (Local Data)")
                            .foregroundColor(.gray)
                    }
                    HStack {
                        Text("Động cơ WebView")
                        Spacer()
                        Text("Apple WKWebsiteDataStore (Isolated)")
                            .foregroundColor(.gray)
                    }
                }

                Section(
                    header: Text("Vùng nguy hiểm"),
                    footer: Text("Đặt lại = xoá MỌI profile, xoá mọi kho dữ liệu web của từng profile và đưa cài đặt về mặc định. Không khôi phục được nếu chưa sao lưu.")
                ) {
                    Button(role: .destructive, action: { resetConfirmStage = 1 }) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text("Đặt lại toàn bộ ứng dụng")
                        }
                    }
                }
            }
            .navigationTitle("Cài đặt OCS Browser")
            .navigationBarItems(trailing: Button("Xong") { dismiss() })
            .sheet(isPresented: $showingBackupSheet) {
                BackupRestoreSheet(manager: manager)
            }
            // Double confirmation for the full reset: ONE alert whose
            // content advances stage 1 -> stage 2 before executing.
            .alert(isPresented: Binding(
                get: { resetConfirmStage > 0 },
                set: { if !$0 { resetConfirmStage = 0 } }
            )) {
                if resetConfirmStage == 1 {
                    return Alert(
                        title: Text("Đặt lại toàn bộ ứng dụng?"),
                        message: Text("Toàn bộ \(manager.profiles.count) profile và dữ liệu đăng nhập của chúng sẽ bị xoá. Chắc chắn tiếp tục?"),
                        primaryButton: .destructive(Text("Tiếp tục")) { resetConfirmStage = 2 },
                        secondaryButton: .cancel()
                    )
                }
                return Alert(
                    title: Text("Xác nhận lần cuối"),
                    message: Text("Hành động này xoá sạch mọi thứ và không undo được. Bấm Xoá tất cả để đặt lại."),
                    primaryButton: .destructive(Text("Xoá tất cả")) {
                        resetConfirmStage = 0
                        manager.resetEverything()
                        dismiss()
                    },
                    secondaryButton: .cancel()
                )
            }
            .onChange(of: manager.settings.viewMode) { _ in manager.persistSettings() }
            .onChange(of: manager.settings.searchEngine) { _ in manager.persistSettings() }
            .onChange(of: manager.settings.lockAppWithBiometrics) { _ in manager.persistSettings() }
            .onChange(of: manager.settings.localServerIP) { _ in manager.persistSettings() }
            .onChange(of: manager.settings.useLiveServerMode) { _ in manager.persistSettings() }
        }
    }

    private func testServer() {
        isTestingServer = true
        serverStatusMessage = ""
        manager.testServerConnection(ip: manager.settings.localServerIP) { result in
            isTestingServer = false
            switch result {
            case .success(let msg):
                serverStatusMessage = msg
                serverStatusOk = true
            case .failure(let error):
                serverStatusMessage = "Lỗi kết nối: \(error.localizedDescription)"
                serverStatusOk = false
            }
        }
    }

    private func syncServer() {
        isSyncingServer = true
        serverStatusMessage = ""
        manager.syncProfilesFromServer(ip: manager.settings.localServerIP) { result in
            isSyncingServer = false
            switch result {
            case .success(let count):
                serverStatusMessage = "Đã đồng bộ thành công \(count) profile từ server máy tính!"
                serverStatusOk = true
            case .failure(let error):
                serverStatusMessage = "Lỗi đồng bộ: \(error.localizedDescription)"
                serverStatusOk = false
            }
        }
    }
}
