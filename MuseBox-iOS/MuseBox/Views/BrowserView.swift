import SwiftUI
import WebKit
import Photos
import UIKit

public struct BrowserView: View {
    @ObservedObject var manager: ProfileManager
    @Binding var currentProfile: Profile
    @Environment(\.dismiss) var dismiss

    @State private var urlString: String = ""
    @State private var canGoBack: Bool = false
    @State private var canGoForward: Bool = false
    @State private var isLoading: Bool = false
    @State private var estimatedProgress: Double = 0.0
    @State private var activeTabId: UUID? = nil
    @State private var webViewRefs: [UUID: WKWebView] = [:]
    @State private var webViewGeneration: Int = 0
    @State private var showingActionAlert: Bool = false
    @State private var alertMessage: String = ""
    @State private var showingFindBar: Bool = false
    @State private var findText: String = ""
    @State private var findMessage: String = ""
    @State private var showingHistorySheet: Bool = false
    @State private var showingBookmarksSheet: Bool = false
    @State private var showingShortcutSheet: Bool = false
    @State private var showingProfileDetailSheet: Bool = false
    @State private var showingBackupSheet: Bool = false
    @State private var showingTabOverview: Bool = false
    @State private var showingDownloadsSheet: Bool = false
    @State private var showingIncognitoSheet: Bool = false
    @ObservedObject private var downloadsManager = DownloadsManager.shared
    @State private var shareFileURL: URL? = nil
    @State private var showingShareSheet: Bool = false
    @State private var isCapturingFullPage: Bool = false
    @FocusState private var isAddressFocused: Bool
    @State private var suggestions: [OmniboxSuggestion] = []
    @State private var suggestTask: DispatchWorkItem? = nil
    @State private var activeSuggestDataTask: URLSessionDataTask? = nil

    struct OmniboxSuggestion: Identifiable, Equatable {
        enum Kind { case bookmark, history, google }
        let id = UUID()
        let kind: Kind
        let title: String
        let subtitle: String?
        let target: String
    }
    // Notice shown when a page tries to bounce the user into an external
    // app (fb://, zalo://, tel:, ...) — the navigation is cancelled so a
    // profile can never leak into the real Facebook/Zalo app by accident.
    @State private var schemeNotice: String = ""
    @State private var showingSchemeNotice: Bool = false
    // Follow-up presentation requested from inside the shortcut grid
    // (a sheet cannot reliably present another sheet, so the grid sets
    // this and BrowserView presents it once the grid has dismissed).
    @State private var pendingShortcutAction: ShortcutFollowUp? = nil

    enum ShortcutFollowUp {
        case history, bookmarks, profileDetail, backup, backToList, savePDF, snapshotPage, downloads, incognito, findInPage, reloadPage, toggleBookmark, clearData
    }

    public init(manager: ProfileManager, currentProfile: Binding<Profile>) {
        self.manager = manager
        self._currentProfile = currentProfile
        self._urlString = State(initialValue: currentProfile.wrappedValue.lastVisitedUrl)
    }

    /// The freshest copy of the profile (tabs live in ProfileManager).
    private var liveProfile: Profile {
        manager.profiles.first(where: { $0.id == currentProfile.id }) ?? currentProfile
    }

    private var activeWebView: WKWebView? {
        guard let activeTabId = activeTabId else { return nil }
        return webViewRefs[activeTabId]
    }

    private var activeTab: BrowserTab? {
        liveProfile.tabs.first(where: { $0.id == activeTabId }) ?? liveProfile.tabs.first
    }

    /// URL of the page currently shown in the active tab (the address bar
    /// text is kept in sync with it by the web view's URL observer).
    private var currentPageUrl: String {
        if !urlString.isEmpty { return urlString }
        return activeTab?.url ?? ""
    }

    private var currentPageBookmarked: Bool {
        !currentPageUrl.isEmpty && manager.isBookmarked(profileId: liveProfile.id, url: currentPageUrl)
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar

            // Loading Progress Bar
            if isLoading {
                ProgressView(value: estimatedProgress, total: 1.0)
                    .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                    .frame(height: 2)
            } else {
                Divider()
            }

            tabBar

            if showingFindBar {
                findBar
            }

            // One real WKWebView per tab, all kept alive in a ZStack; only the
            // active tab is visible/touchable. All of them share the profile's
            // own data store (cookies/session), never another profile's.
            ZStack {
                ForEach(liveProfile.tabs) { tab in
                    TabWebViewRepresentable(
                        tab: tab,
                        profile: liveProfile,
                        manager: manager,
                        activeTabId: $activeTabId,
                        canGoBack: $canGoBack,
                        canGoForward: $canGoForward,
                        isLoading: $isLoading,
                        estimatedProgress: $estimatedProgress,
                        currentUrlString: $urlString,
                        webViewRefs: $webViewRefs,
                        schemeNotice: $schemeNotice,
                        showingSchemeNotice: $showingSchemeNotice
                    )
                    // Proxy / UA / utility changes must recreate the web view:
                    // WebKit only applies proxyConfigurations + content rules
                    // to web content processes created after they are set.
                    .id("\(tab.id.uuidString)|\(liveProfile.proxy)|\(liveProfile.proxyType)|\(liveProfile.userAgent)|\(manager.settings.defaultUserAgent)|\(liveProfile.adBlockEnabled)|\(liveProfile.darkModeEnabled)|\(liveProfile.desktopMode)|\(liveProfile.pageZoom)|\(webViewGeneration)")
                    .opacity(tab.id == activeTabId ? 1 : 0)
                    .allowsHitTesting(tab.id == activeTabId)
                }

                // Chrome-Style Google Autocomplete + History/Bookmarks Dropdown
                if isAddressFocused && !suggestions.isEmpty {
                    omniboxSuggestionsOverlay
                }
            }

            bottomBar
        }
        .alert(isPresented: $showingActionAlert) {
            Alert(title: Text("Thông báo"), message: Text(alertMessage), dismissButton: .default(Text("OK")))
        }
        // v3.4 (per Antigravity review): leaving the browser flushes
        // any debounced profile save immediately.
        .onDisappear {
            manager.flushPendingSave()
        }
        // v3.1: history is finally reachable from inside the browser.
        // Picking an entry loads it in the ACTIVE tab of this profile.
        .sheet(isPresented: $showingHistorySheet) {
            ProfileHistorySheet(manager: manager, profile: liveProfile) { url in
                navigateToUrlString(url)
            }
        }
        .sheet(isPresented: $showingBookmarksSheet) {
            ProfileBookmarksSheet(manager: manager, profile: liveProfile) { url in
                navigateToUrlString(url)
            }
        }
        // v3.1: shortcut grid (top-left menu button). Follow-up sheets are
        // presented from onDismiss — see pendingShortcutAction.
        .sheet(isPresented: $showingShortcutSheet, onDismiss: runPendingShortcutAction) {
            BrowserShortcutGridSheet(
                manager: manager,
                profile: liveProfile,
                isBookmarked: currentPageBookmarked,
                onOpenService: { url in navigateToUrlString(url) },
                onNewTab: { createNewTab() },
                onToggleDesktopMode: { toggleDesktopMode() },
                onSetPageZoom: { zoom in setPageZoom(zoom) },
                onFollowUp: { action in pendingShortcutAction = action }
            )
        }
        .sheet(isPresented: $showingProfileDetailSheet) {
            ProfileDetailSheet(manager: manager, profile: liveProfile)
        }
        .sheet(isPresented: $showingBackupSheet) {
            BackupRestoreSheet(manager: manager)
        }
        .sheet(isPresented: $showingDownloadsSheet) {
            DownloadsSheet(manager: manager)
        }
        .sheet(isPresented: $showingIncognitoSheet) {
            IncognitoBrowserSheet()
        }
        .sheet(isPresented: $showingShareSheet) {
            if let url = shareFileURL {
                ShareSheet(activityItems: [url])
            }
        }
        .alert(isPresented: $showingSchemeNotice) {
            Alert(title: Text("Đã chặn mở app ngoài"), message: Text(schemeNotice), dismissButton: .default(Text("OK")))
        }
        .sheet(isPresented: $showingTabOverview) {
            TabOverviewSheet(
                manager: manager,
                profile: liveProfile,
                onSelectTab: { tab in
                    activeTabId = tab.id
                    manager.setActiveTab(profileId: liveProfile.id, tabId: tab.id)
                    urlString = tab.url
                },
                onNewTab: { createNewTab() }
            )
        }
        .onAppear {
            let tab = manager.ensureTabs(for: liveProfile)
            activeTabId = tab.id
            urlString = tab.url
            manager.refreshLoginStatus(for: liveProfile)
        }
        .onDisappear {
            // v3.1 per-profile option: wipe CACHE ONLY when leaving the
            // browser. Cookies and localStorage survive, so the profile
            // stays logged in.
            if liveProfile.autoClearCache {
                manager.clearCacheOnly(for: liveProfile)
            }
        }
        .onChange(of: currentProfile.id) { _ in
            // Switched profile from the quick menu: reset to its own tabs.
            let tab = manager.ensureTabs(for: liveProfile)
            activeTabId = tab.id
            urlString = tab.url
            webViewRefs = [:]
        }
        .onChange(of: liveProfile.activeTabId) { newId in
            // A tab was activated outside this view's own controls — e.g. a
            // window.open popup created a new tab via the manager, or a
            // history/bookmark pick in the detail sheet added one.
            guard let newId = newId, newId != activeTabId,
                  let tab = liveProfile.tabs.first(where: { $0.id == newId }) else { return }
            activeTabId = tab.id
            urlString = tab.url
        }
    }

    private func runPendingShortcutAction() {
        guard let action = pendingShortcutAction else { return }
        pendingShortcutAction = nil
        switch action {
        case .history: showingHistorySheet = true
        case .bookmarks: showingBookmarksSheet = true
        case .profileDetail: showingProfileDetailSheet = true
        case .backup: showingBackupSheet = true
        case .backToList: dismiss()
        case .savePDF: savePageAsPDF()
        case .snapshotPage: captureAndSaveFullPageToPhotos()
        case .downloads: showingDownloadsSheet = true
        case .incognito: showingIncognitoSheet = true
        case .findInPage: withAnimation { showingFindBar = true }
        case .reloadPage: activeWebView?.reload()
        case .toggleBookmark: toggleBookmarkForCurrentPage()
        case .clearData:
            Task {
                await manager.clearData(for: currentProfile)
                webViewGeneration += 1
                alertMessage = "Đã dọn sạch Cookie, Cache và Session của \(currentProfile.name)!"
                showingActionAlert = true
            }
        }
    }

    private func setPageZoom(_ zoom: Double) {
        var updated = liveProfile
        updated.pageZoom = min(2.0, max(0.5, zoom))
        manager.updateProfile(updated)
    }

    // MARK: Save page as PDF / snapshot (v3.1)
    //
    // Files land in the profile's OWN folder:
    // Documents/Profiles/<profile UUID>/ — never in a shared folder, so
    // one profile's saved pages are never mixed with another's.

    private func pageFileBaseName() -> String {
        if let title = activeTab?.title, !title.isEmpty { return title }
        if let host = URL(string: currentPageUrl)?.host { return host }
        return "Trang web"
    }

    private func savePageAsPDF() {
        guard let webView = activeWebView else { return }
        webView.createPDF(configuration: WKPDFConfiguration()) { result in
            DispatchQueue.main.async {
                switch result {
                case .success(let data):
                    if let url = manager.saveBrowserFile(data: data, profile: liveProfile, baseName: pageFileBaseName(), fileExtension: "pdf") {
                        shareFileURL = url
                        showingShareSheet = true
                    } else {
                        alertMessage = "Không lưu được file PDF."
                        showingActionAlert = true
                    }
                case .failure(let error):
                    alertMessage = "Không tạo được PDF: \(error.localizedDescription)"
                    showingActionAlert = true
                }
            }
        }
    }

    private func captureAndSaveFullPageToPhotos() {
        guard !isCapturingFullPage, let webView = activeWebView else { return }
        let pageSize = webView.bounds.size
        guard pageSize.width > 0, pageSize.height > 0 else { return }

        isCapturingFullPage = true
        let scrollView = webView.scrollView
        let originalOffset = scrollView.contentOffset
        let rawHeight = max(pageSize.height, scrollView.contentSize.height)
        // Cap at 18,000pt to stay safe against iPhone memory limits on infinite-scroll pages
        let totalHeight = min(rawHeight, 18000)

        var offsets: [CGFloat] = []
        var y: CGFloat = 0
        while y < totalHeight - 0.5 {
            let clamped = min(y, max(0, totalHeight - pageSize.height))
            if offsets.last != clamped {
                offsets.append(clamped)
            }
            if y + pageSize.height >= totalHeight - 0.5 { break }
            y += pageSize.height
        }
        if offsets.isEmpty { offsets = [0] }

        var capturedSlices: [(offset: CGFloat, image: UIImage)] = []

        func finishCapture() {
            scrollView.setContentOffset(originalOffset, animated: false)
            guard !capturedSlices.isEmpty else {
                isCapturingFullPage = false
                alertMessage = "Không chụp được ảnh toàn trang."
                showingActionAlert = true
                return
            }

            let format = UIGraphicsImageRendererFormat()
            format.scale = totalHeight > 9000 ? 1.5 : min(UIScreen.main.scale, 2.0)
            format.opaque = true
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: pageSize.width, height: totalHeight), format: format)
            let fullImage = renderer.image { _ in
                for slice in capturedSlices {
                    slice.image.draw(in: CGRect(x: 0, y: slice.offset, width: pageSize.width, height: pageSize.height))
                }
            }

            // Also keep an archive copy in the profile's isolated folder
            let savedFileURL: URL? = fullImage.pngData().flatMap {
                manager.saveBrowserFile(data: $0, profile: liveProfile, baseName: pageFileBaseName() + "_FullPage", fileExtension: "png")
            }

            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                if status == .authorized || status == .limited {
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetChangeRequest.creationRequestForAsset(from: fullImage)
                    }) { success, error in
                        DispatchQueue.main.async {
                            isCapturingFullPage = false
                            if success {
                                alertMessage = "Đã chụp Full Page (\(Int(pageSize.width))×\(Int(totalHeight))pt) và lưu thẳng vào thư viện Ảnh trên iPhone!"
                                showingActionAlert = true
                            } else if let url = savedFileURL {
                                shareFileURL = url
                                showingShareSheet = true
                            } else {
                                alertMessage = "Lỗi lưu ảnh vào thư viện: \(error?.localizedDescription ?? "không rõ")"
                                showingActionAlert = true
                            }
                        }
                    }
                } else {
                    DispatchQueue.main.async {
                        isCapturingFullPage = false
                        if let url = savedFileURL {
                            shareFileURL = url
                            showingShareSheet = true
                        } else {
                            alertMessage = "Vui lòng cấp quyền Thêm Ảnh cho OCS Browser trong Cài đặt iPhone."
                            showingActionAlert = true
                        }
                    }
                }
            }
        }

        func captureStep(_ index: Int) {
            if index >= offsets.count {
                finishCapture()
                return
            }
            let offsetY = offsets[index]
            scrollView.setContentOffset(CGPoint(x: 0, y: offsetY), animated: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                let config = WKSnapshotConfiguration()
                config.rect = CGRect(origin: .zero, size: pageSize)
                if #available(iOS 13.0, *) {
                    config.afterScreenUpdates = true
                }
                webView.takeSnapshot(with: config) { image, _ in
                    DispatchQueue.main.async {
                        if let image = image {
                            capturedSlices.append((offset: offsetY, image: image))
                        }
                        captureStep(index + 1)
                    }
                }
            }
        }

        captureStep(0)
    }

    private func createNewTab() {
        let tab = manager.addTab(to: liveProfile.id, url: liveProfile.lastVisitedUrl)
        activeTabId = tab.id
        urlString = tab.url
    }

    private func toggleDesktopMode() {
        var updated = liveProfile
        updated.desktopMode.toggle()
        manager.updateProfile(updated)
    }

    // MARK: - Bars (Chrome iOS Layout)

    private var topBar: some View {
        HStack(spacing: 8) {
            // Back to Profiles Grid
            Button(action: { dismiss() }) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.blue)
                    // v3.4 UX: 32pt was below Apple's 44pt touch target —
                    // visibly bigger circle, and the button below gets a
                    // full 44pt hit area via contentShape.
                    .frame(width: 38, height: 38)
                    .background(Color.black.opacity(0.05))
                    .clipShape(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .fixedSize()

            // Chrome-Style Capsule Omnibox
            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.green)

                TextField(
                    "",
                    text: $urlString,
                    prompt: Text("Tìm kiếm hoặc nhập URL").foregroundColor(.gray)
                )
                .focused($isAddressFocused)
                .onSubmit {
                    navigateToUrlString(urlString)
                }
                .onChange(of: urlString) { newValue in
                    if isAddressFocused {
                        scheduleSuggestions(for: newValue)
                    }
                }
                .onChange(of: isAddressFocused) { focused in
                    if focused {
                        // v3.4 UX (user request): tapping the address bar
                        // selects the WHOLE current URL, Chrome-iOS style,
                        // so the user can type a new search/address
                        // immediately — no manual select-all + delete
                        // first. sendAction goes to the first responder,
                        // which is this text field right after focus.
                        // v3.4.1: 0.06s delay (per Antigravity review) —
                        // a bare async can fire one beat before the
                        // UITextField has actually become first
                        // responder, dropping the select-all.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                            UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
                        }
                        scheduleSuggestions(for: urlString)
                    } else {
                        suggestTask?.cancel()
                        activeSuggestDataTask?.cancel()
                        suggestions = []
                    }
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Color(red: 0.08, green: 0.08, blue: 0.12))
                .tint(.blue)
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .keyboardType(.URL)

                if !urlString.isEmpty {
                    Button(action: {
                        urlString = ""
                        suggestions = []
                        isAddressFocused = true
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.gray)
                            // v3.4 UX: bare 13pt glyph was nearly
                            // untappable; give it a real hit frame.
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                    }
                }

                Button(action: { activeWebView?.reload() }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.black.opacity(0.65))
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(Color(red: 0.94, green: 0.95, blue: 0.97))
            .clipShape(Capsule())
            .layoutPriority(1)

            // Compact Profile Switcher Pill (single line, never wraps vertically)
            Menu {
                Section("Đổi nhanh Profile") {
                    ForEach(manager.profiles) { profile in
                        Button(action: {
                            switchToProfile(profile)
                        }) {
                            HStack {
                                Text(profile.name)
                                if profile.id == currentProfile.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section("Dữ liệu Profile này") {
                    Button(role: .destructive, action: {
                        Task {
                            await manager.clearData(for: currentProfile)
                            webViewGeneration += 1
                            alertMessage = "Đã dọn sạch Cookie, Cache và Session của \(currentProfile.name)!"
                            showingActionAlert = true
                        }
                    }) {
                        Label("Xoá sạch Cookie & Cache", systemImage: "trash")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                    Text(currentProfile.name)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.black.opacity(0.85))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.gray)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.06))
                .clipShape(Capsule())
                .frame(maxWidth: 110)
                .fixedSize(horizontal: true, vertical: true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.white)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(liveProfile.tabs) { tab in
                        HStack(spacing: 5) {
                            Button(action: {
                                activeTabId = tab.id
                                manager.setActiveTab(profileId: liveProfile.id, tabId: tab.id)
                                urlString = tab.url
                            }) {
                                Text(tab.title.isEmpty ? (URL(string: tab.url)?.host ?? tab.url) : tab.title)
                                    .font(.system(size: 12, weight: tab.id == activeTabId ? .bold : .medium))
                                    .lineLimit(1)
                                    .frame(maxWidth: 100)
                                    .foregroundColor(tab.id == activeTabId ? .white : .black.opacity(0.75))
                            }

                            Button(action: {
                                closeTab(tab)
                            }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(tab.id == activeTabId ? .white.opacity(0.9) : .gray)
                                    // v3.4 UX: the close glyph was 8pt with
                                    // no frame at all — give it a 24pt hit
                                    // area inside the chip.
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(tab.id == activeTabId ? Color.blue : Color.black.opacity(0.06))
                        .clipShape(Capsule())
                        .fixedSize()
                    }
                }
            }

            // 1-Tap Full-Page Screenshot (auto-saves to iPhone Photos)
            Button(action: { captureAndSaveFullPageToPhotos() }) {
                if isCapturingFullPage {
                    ProgressView()
                        .scaleEffect(0.8)
                        .frame(width: 34, height: 34)
                } else {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.blue)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
            }
            .disabled(isCapturingFullPage)
            .fixedSize()

            // Quick Bookmark Star
            Button(action: { toggleBookmarkForCurrentPage() }) {
                Image(systemName: currentPageBookmarked ? "star.fill" : "star")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(currentPageBookmarked ? .orange : .black.opacity(0.65))
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .fixedSize()

            // 1-Tap Anti-Detect Leak Check Pill
            Button(action: {
                navigateToUrlString("https://browserleaks.com/canvas")
            }) {
                HStack(spacing: 3) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 12, weight: .bold))
                    Text("#\(currentProfile.antiDetectSeedHex)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .lineLimit(1)
                }
                .foregroundColor(.purple)
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .background(Color.purple.opacity(0.12))
                .clipShape(Capsule())
                .fixedSize()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.white)
    }

    private var findBar: some View {
        HStack(spacing: 8) {
            TextField(
                "",
                text: $findText,
                prompt: Text("Tìm trong trang...").foregroundColor(.gray)
            )
            .onSubmit { runFind() }
            .font(.system(size: 15))
            .foregroundColor(Color(red: 0.08, green: 0.08, blue: 0.12))
            .tint(.blue)
            .autocapitalization(.none)
            .disableAutocorrection(true)

            if !findMessage.isEmpty {
                Text(findMessage)
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            }

            Button("Tìm") { runFind() }
                .font(.system(size: 15, weight: .semibold))

            Button(action: {
                showingFindBar = false
                findMessage = ""
            }) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.gray)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(red: 0.97, green: 0.97, blue: 0.99))
    }

    // Exact Chrome iOS 5-Button Bottom Toolbar: [ ← ] [ → ] [ + ] [ □ N ] [ ••• ]
    private var bottomBar: some View {
        HStack {
            // Back
            Button(action: { activeWebView?.goBack() }) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(canGoBack ? .black.opacity(0.8) : .gray.opacity(0.35))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .disabled(!canGoBack)

            // Forward
            Button(action: { activeWebView?.goForward() }) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(canGoForward ? .black.opacity(0.8) : .gray.opacity(0.35))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .disabled(!canGoForward)

            // New Tab (+) — Chrome center circle button
            Button(action: { createNewTab() }) {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.black.opacity(0.85))
                    .frame(width: 38, height: 38)
                    .background(Color.black.opacity(0.08))
                    .clipShape(Circle())
            }
            .frame(maxWidth: .infinity, minHeight: 44)

            // Tab Overview [ N ] — Chrome square counter
            Button(action: { showingTabOverview = true }) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.black.opacity(0.75), lineWidth: 1.7)
                        .frame(width: 22, height: 22)
                    Text("\(liveProfile.tabs.count)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.black.opacity(0.85))
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }

            // Chrome More Menu (...)
            Button(action: { showingShortcutSheet = true }) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.black.opacity(0.8))
                    if downloadsManager.activeCount > 0 {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 7, height: 7)
                            .offset(x: 5, y: -5)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.white)
        .overlay(Divider(), alignment: .top)
    }

    // MARK: - Actions

    private func toggleBookmarkForCurrentPage() {
        let url = currentPageUrl
        guard !url.isEmpty else { return }
        let title = activeTab?.title ?? ""
        manager.toggleBookmark(profileId: liveProfile.id, url: url, title: title)
    }

    private func runFind() {
        guard let webView = activeWebView, !findText.isEmpty else { return }
        webView.find(findText) { result in
            findMessage = result.matchFound ? "Có kết quả" : "Không thấy"
        }
    }

    private func closeTab(_ tab: BrowserTab) {
        manager.closeTab(profileId: liveProfile.id, tabId: tab.id)
        let updated = liveProfile
        if let newActive = updated.tabs.first(where: { $0.id == updated.activeTabId }) ?? updated.tabs.first {
            activeTabId = newActive.id
            urlString = newActive.url
        }
    }

    private func navigateToUrlString(_ text: String) {
        isAddressFocused = false
        suggestTask?.cancel()
        activeSuggestDataTask?.cancel()
        suggestions = []

        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return }
        if !clean.lowercased().hasPrefix("http://") && !clean.lowercased().hasPrefix("https://") {
            if clean.contains(".") && !clean.contains(" ") {
                clean = "https://" + clean
            } else {
                // Omnibox search uses the user's chosen default search
                // engine (Settings → Máy tìm kiếm mặc định).
                clean = manager.settings.searchUrl(for: clean)
            }
        }
        urlString = clean

        if let url = URL(string: clean) {
            activeWebView?.load(URLRequest(url: url))
        }
    }

    // MARK: - Google Omnibox Suggestions

    private var omniboxSuggestionsOverlay: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.18)
                .onTapGesture {
                    isAddressFocused = false
                    suggestions = []
                }

            ScrollView {
                VStack(spacing: 0) {
                    ForEach(suggestions) { item in
                        HStack(spacing: 12) {
                            Image(systemName: item.kind == .bookmark ? "star.fill" : (item.kind == .history ? "clock.arrow.circlepath" : "magnifyingglass"))
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(item.kind == .bookmark ? .orange : .gray)
                                .frame(width: 22)

                            Button(action: {
                                navigateToUrlString(item.target)
                            }) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Color(red: 0.08, green: 0.08, blue: 0.12))
                                        .lineLimit(1)
                                    if let sub = item.subtitle, !sub.isEmpty {
                                        Text(sub)
                                            .font(.system(size: 11))
                                            .foregroundColor(.blue)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PlainButtonStyle())

                            // Autofill arrow (puts suggestion text into omnibox to keep typing)
                            Button(action: {
                                urlString = item.kind == .google ? item.title + " " : item.target
                            }) {
                                Image(systemName: "arrow.up.left")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.gray)
                                    .padding(6)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)

                        if item.id != suggestions.last?.id {
                            Divider().padding(.leading, 48)
                        }
                    }
                }
            }
            .frame(maxHeight: 300)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.14), radius: 10, x: 0, y: 4)
            .padding(.horizontal, 10)
            .padding(.top, 4)
        }
    }

    private func scheduleSuggestions(for query: String) {
        suggestTask?.cancel()
        activeSuggestDataTask?.cancel()

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isAddressFocused, !trimmed.isEmpty else {
            suggestions = []
            return
        }

        // Don't send full URLs (http/https) to Google Suggest unless typing a query/domain fragment
        let lower = trimmed.lowercased()
        let isFullSchemeUrl = lower.hasPrefix("http://") || lower.hasPrefix("https://")

        // 1. Instant local matches from THIS profile's bookmarks & history
        var localMatches: [OmniboxSuggestion] = []
        var seenTargets = Set<String>()

        for bm in liveProfile.bookmarks {
            if bm.title.lowercased().contains(lower) || bm.url.lowercased().contains(lower) {
                if seenTargets.insert(bm.url).inserted {
                    localMatches.append(OmniboxSuggestion(kind: .bookmark, title: bm.title.isEmpty ? bm.url : bm.title, subtitle: bm.url, target: bm.url))
                }
            }
            if localMatches.count >= 2 { break }
        }

        for h in liveProfile.history {
            if h.title.lowercased().contains(lower) || h.url.lowercased().contains(lower) {
                if seenTargets.insert(h.url).inserted {
                    localMatches.append(OmniboxSuggestion(kind: .history, title: h.title.isEmpty ? h.url : h.title, subtitle: h.url, target: h.url))
                }
            }
            if localMatches.count >= 4 { break }
        }

        self.suggestions = localMatches

        if isFullSchemeUrl { return }

        // 2. Debounced live Google Suggest / Autocomplete API
        let work = DispatchWorkItem { [trimmed, localMatches] in
            guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return }
            let endpoint: String
            switch manager.settings.searchEngine {
            case "duckduckgo":
                endpoint = "https://duckduckgo.com/ac/?q=\(encoded)&type=list"
            case "bing":
                endpoint = "https://api.bing.com/osjson.aspx?query=\(encoded)"
            default:
                endpoint = "https://suggestqueries.google.com/complete/search?client=firefox&hl=vi&ie=utf8&oe=utf8&q=\(encoded)"
            }
            guard let url = URL(string: endpoint) else { return }

            var req = URLRequest(url: url)
            req.timeoutInterval = 4
            // v3.4 PRIVACY (per Antigravity review): suggestions used to
            // go through URLSession.shared — the device's REAL IP, even
            // for proxied profiles, leaking the typed query's traffic
            // around the proxy. Route the request through the SAME
            // proxy as this profile's web views (same mechanism as
            // ProfileManager.testProxy). The ephemeral session is
            // invalidated as soon as its task completes or is cancelled.
            let suggestConfig = URLSessionConfiguration.ephemeral
            suggestConfig.proxyConfigurations = ProxySupport.proxyConfigurations(from: liveProfile.proxy, type: liveProfile.proxyType)
            suggestConfig.timeoutIntervalForRequest = 4
            let suggestSession = URLSession(configuration: suggestConfig)
            let dataTask = suggestSession.dataTask(with: req) { data, _, _ in
                suggestSession.finishTasksAndInvalidate()
                guard let data = data,
                      let root = try? JSONSerialization.jsonObject(with: data) as? [Any],
                      root.count > 1,
                      let list = root[1] as? [String] else {
                    return
                }
                DispatchQueue.main.async {
                    guard self.isAddressFocused,
                          self.urlString.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed else {
                        return
                    }
                    var combined = localMatches
                    var usedTitles = Set(localMatches.map { $0.title.lowercased() })
                    for item in list {
                        let clean = item.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty, usedTitles.insert(clean.lowercased()).inserted else { continue }
                        combined.append(OmniboxSuggestion(kind: .google, title: clean, subtitle: nil, target: clean))
                        if combined.count >= 9 { break }
                    }
                    self.suggestions = combined
                }
            }
            self.activeSuggestDataTask = dataTask
            dataTask.resume()
        }
        suggestTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: work)
    }

    private func switchToProfile(_ profile: Profile) {
        currentProfile = profile
    }
}

// MARK: - Per-tab WKWebView Representable

struct TabWebViewRepresentable: UIViewRepresentable {
    let tab: BrowserTab
    let profile: Profile
    let manager: ProfileManager
    @Binding var activeTabId: UUID?
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var isLoading: Bool
    @Binding var estimatedProgress: Double
    @Binding var currentUrlString: String
    @Binding var webViewRefs: [UUID: WKWebView]
    @Binding var schemeNotice: String
    @Binding var showingSchemeNotice: Bool

    var isActiveTab: Bool { activeTabId == tab.id }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()

        // The profile's OWN data store — proxy is applied inside
        // ProfileManager.websiteDataStore(for:) via proxyConfigurations.
        config.websiteDataStore = manager.websiteDataStore(for: profile)
        config.allowsInlineMediaPlayback = true

        // v3.1 desktop mode: must be set on the configuration BEFORE the
        // WKWebView is created from it (the web view copies the config).
        if profile.desktopMode {
            config.defaultWebpagePreferences.preferredContentMode = .desktop
        }

        // v3.2 Anti-Detect Engine: Deterministic Canvas, Audio, WebGL & Hardware Noise
        let antiDetectScript = WKUserScript(
            source: AntiDetectEngine.script(for: profile),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(antiDetectScript)

        // Utility: dark mode via injected CSS (real WKUserScript mechanism).
        if profile.darkModeEnabled {
            let darkScript = WKUserScript(
                source: """
                (function() {
                    var style = document.createElement('style');
                    style.textContent = 'html { background: #111 !important; } body { filter: invert(0.92) hue-rotate(180deg); background: #fff; } img, video, picture, canvas { filter: invert(1) hue-rotate(180deg); }';
                    (document.head || document.documentElement).appendChild(style);
                })();
                """,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: false
            )
            config.userContentController.addUserScript(darkScript)
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        // The UI delegate is what lets window.open / target=_blank create
        // a new tab (see the coordinator) — without it those taps are
        // silently ignored, which breaks Google/Facebook login flows.
        webView.uiDelegate = context.coordinator

        // v3.1: a profile WITHOUT its own UA falls back to the app-wide
        // Safari UA from settings. A bare WKWebView UA (no "Safari" token)
        // makes Google's sign-in pages block or loop the login, which is
        // exactly what broke Google/YouTube sign-in in the pushed v3.
        // Desktop mode (per profile) wins over both: macOS Safari UA +
        // desktop content mode.
        if profile.desktopMode {
            webView.customUserAgent = profile.userAgent.isEmpty
                ? AppSettings.desktopUserAgent
                : profile.userAgent
        } else {
            webView.customUserAgent = profile.userAgent.isEmpty
                ? manager.settings.defaultUserAgent
                : profile.userAgent
        }

        // v3.1: per-profile page zoom (50%–200%).
        webView.pageZoom = CGFloat(profile.pageZoom)

        context.coordinator.setupObservers(for: webView)

        let tabId = tab.id
        DispatchQueue.main.async {
            self.webViewRefs[tabId] = webView
        }

        // Utility: ad blocking via WKContentRuleList. The initial load waits
        // for the rule list so the first page is already filtered.
        if profile.adBlockEnabled {
            AdBlockRules.install(into: config.userContentController) {
                if let initialURL = URL(string: tab.url) {
                    webView.load(URLRequest(url: initialURL))
                }
            }
        } else if let initialURL = URL(string: tab.url) {
            webView.load(URLRequest(url: initialURL))
        }

        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        let zoom = CGFloat(profile.pageZoom)
        if uiView.pageZoom != zoom {
            uiView.pageZoom = zoom
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.invalidateObservers()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var parent: TabWebViewRepresentable
        var observers: [NSKeyValueObservation] = []

        init(_ parent: TabWebViewRepresentable) {
            self.parent = parent
        }

        // MARK: External-scheme guard (fb://, zalo://, tel:, intent:, ...)
        //
        // CHOSEN APPROACH (least architectural conflict): cancel the
        // navigation and show a small notice — no ask-first dialog,
        // because a dialog from inside decidePolicyFor would race the
        // navigation decision handler. Goal: tapping a link inside a
        // profile must never bounce the user into the REAL Facebook/Zalo
        // app, which would link this profile to the device's main
        // accounts. Only web-safe schemes are allowed through.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // v3.1 downloads: links marked as downloads (download
            // attribute / Alt-click semantics) become a WKDownload.
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
                return
            }
            guard let url = navigationAction.request.url,
                  let scheme = url.scheme?.lowercased() else {
                decisionHandler(.allow)
                return
            }
            let allowedSchemes: Set<String> = ["http", "https", "about", "data", "blob", "file"]
            if allowedSchemes.contains(scheme) {
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
            let message = "Trang web vừa thử mở app ngoài bằng scheme \"\(scheme)://\". Đã chặn để profile không bị đá sang app thật (Facebook/Zalo...) làm lộ liên kết tài khoản."
            DispatchQueue.main.async {
                self.parent.schemeNotice = message
                self.parent.showingSchemeNotice = true
            }
        }

        // MARK: Downloads (v3.1, WKDownload)
        //
        // A response WebKit cannot display (unknown MIME type) or that
        // the server marks as an attachment becomes a download. The
        // WKDownload runs inside THIS profile's web view / data store,
        // so it goes through the profile's proxy and login session —
        // files behind a login (e.g. Google Drive web) download fine.
        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if !navigationResponse.canShowMIMEType {
                decisionHandler(.download)
                return
            }
            if let http = navigationResponse.response as? HTTPURLResponse,
               let disposition = http.value(forHTTPHeaderField: "Content-Disposition")?.lowercased(),
               disposition.contains("attachment") {
                decisionHandler(.download)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            DownloadsManager.shared.register(download, profileId: parent.profile.id)
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            DownloadsManager.shared.register(download, profileId: parent.profile.id)
        }

        // MARK: Popups / new-window requests (window.open, target=_blank)
        //
        // CHOSEN APPROACH: this app keeps one SwiftUI representable per tab
        // in a ZStack, so returning a hand-made WKWebView here would sit
        // outside that model (no tab chip, no observers, wrong lifetime).
        // Instead the target URL is opened in a NEW TAB of the SAME profile
        // via ProfileManager.addTab — SwiftUI then builds that tab's own
        // web view, which loads the URL itself — and we return nil (no
        // extra web view for WebKit to manage). BrowserView observes the
        // manager's activeTabId and switches to the new tab.
        // Login flows (Google/Facebook) that open a popup therefore land
        // in a real tab of the same profile, with the same cookies/store.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            guard let url = navigationAction.request.url else { return nil }
            let profileId = parent.profile.id
            let urlString = url.absoluteString
            DispatchQueue.main.async {
                self.parent.manager.addTab(to: profileId, url: urlString)
            }
            return nil
        }

        // v3.4 (per Antigravity review): history is logged HERE — once
        // per completed main-frame navigation, with the FINAL URL and
        // the page's real title. It used to be logged from the url KVO
        // observer, which recorded every intermediate redirect hop
        // (l.facebook.com, lm.facebook.com, login redirects, ...) as
        // its own history entry and forced a model mutation mid-load.
        // Trade-off, accepted: SPA pushState navigations no longer
        // create history entries (no navigation finishes for them).
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard let url = webView.url?.absoluteString else { return }
            parent.manager.logHistory(
                profileId: parent.profile.id,
                url: url,
                title: webView.title ?? ""
            )
        }

        func invalidateObservers() {
            observers.forEach { $0.invalidate() }
            observers = []
        }

        func setupObservers(for webView: WKWebView) {
            observers.append(
                webView.observe(\.canGoBack, options: .new) { [weak self] webView, _ in
                    guard let self = self, self.parent.isActiveTab else { return }
                    DispatchQueue.main.async { self.parent.canGoBack = webView.canGoBack }
                }
            )
            observers.append(
                webView.observe(\.canGoForward, options: .new) { [weak self] webView, _ in
                    guard let self = self, self.parent.isActiveTab else { return }
                    DispatchQueue.main.async { self.parent.canGoForward = webView.canGoForward }
                }
            )
            observers.append(
                webView.observe(\.isLoading, options: .new) { [weak self] webView, _ in
                    guard let self = self, self.parent.isActiveTab else { return }
                    DispatchQueue.main.async { self.parent.isLoading = webView.isLoading }
                }
            )
            observers.append(
                webView.observe(\.estimatedProgress, options: .new) { [weak self] webView, _ in
                    guard let self = self, self.parent.isActiveTab else { return }
                    DispatchQueue.main.async {
                        // v3.4 PERF: KVO fires many times per load; only
                        // publish when the value visibly moved.
                        if abs(self.parent.estimatedProgress - webView.estimatedProgress) > 0.001 {
                            self.parent.estimatedProgress = webView.estimatedProgress
                        }
                    }
                }
            )
            observers.append(
                webView.observe(\.url, options: .new) { [weak self] webView, _ in
                    guard let self = self else { return }
                    if let url = webView.url?.absoluteString {
                        let title = webView.title ?? ""
                        DispatchQueue.main.async {
                            if self.parent.isActiveTab {
                                self.parent.currentUrlString = url
                            }
                            self.parent.manager.updateTab(
                                profileId: self.parent.profile.id,
                                tabId: self.parent.tab.id,
                                url: url,
                                title: title
                            )
                            // v3.4: history is NO LONGER logged here —
                            // this observer fires for every redirect hop.
                            // See webView(_:didFinish:) in the
                            // Coordinator, which logs the final URL once.
                        }
                    }
                }
            )
            observers.append(
                webView.observe(\.title, options: .new) { [weak self] webView, _ in
                    guard let self = self else { return }
                    if let url = webView.url?.absoluteString {
                        let title = webView.title ?? ""
                        DispatchQueue.main.async {
                            self.parent.manager.updateTab(
                                profileId: self.parent.profile.id,
                                tabId: self.parent.tab.id,
                                url: url,
                                title: title
                            )
                        }
                    }
                }
            )
        }

        deinit {
            invalidateObservers()
        }
    }
}

// MARK: - Chrome-Style Menu Sheet ([•••] bottom right)
struct BrowserShortcutGridSheet: View {
    @ObservedObject var manager: ProfileManager
    let profile: Profile
    let isBookmarked: Bool
    let onOpenService: (String) -> Void
    let onNewTab: () -> Void
    let onToggleDesktopMode: () -> Void
    let onSetPageZoom: (Double) -> Void
    let onFollowUp: (BrowserView.ShortcutFollowUp) -> Void
    @Environment(\.dismiss) var dismiss

    @State private var proxyResult: String = ""
    @State private var isTestingProxy: Bool = false
    @State private var zoom: Double

    init(manager: ProfileManager,
         profile: Profile,
         isBookmarked: Bool,
         onOpenService: @escaping (String) -> Void,
         onNewTab: @escaping () -> Void,
         onToggleDesktopMode: @escaping () -> Void,
         onSetPageZoom: @escaping (Double) -> Void,
         onFollowUp: @escaping (BrowserView.ShortcutFollowUp) -> Void) {
        self.manager = manager
        self.profile = profile
        self.isBookmarked = isBookmarked
        self.onOpenService = onOpenService
        self.onNewTab = onNewTab
        self.onToggleDesktopMode = onToggleDesktopMode
        self.onSetPageZoom = onSetPageZoom
        self.onFollowUp = onFollowUp
        self._zoom = State(initialValue: profile.pageZoom)
    }

    private struct Service {
        let name: String
        let url: String
        let icon: String
        let color: Color
        let type: ProfileType?
    }

    private var orderedServices: [Service] {
        let all: [Service] = [
            Service(name: "Facebook", url: "https://www.facebook.com", icon: "f.circle.fill", color: .blue, type: .facebook),
            Service(name: "YouTube", url: "https://www.youtube.com", icon: "play.rectangle.fill", color: .red, type: .youtube),
            Service(name: "Zalo", url: "https://chat.zalo.me", icon: "message.fill", color: Color(red: 0.0, green: 0.41, blue: 1.0), type: .zalo),
            Service(name: "Muse AI", url: "https://muse.ai", icon: "waveform.circle.fill", color: .purple, type: .claude),
            Service(name: "Gmail", url: "https://mail.google.com", icon: "envelope.fill", color: Color(red: 0.92, green: 0.26, blue: 0.21), type: .google),
            Service(name: "Google", url: "https://www.google.com", icon: "magnifyingglass.circle.fill", color: .gray, type: nil)
        ]
        guard profile.profileType != .web,
              let index = all.firstIndex(where: { $0.type == profile.profileType }) else {
            return all
        }
        var copy = all
        let first = copy.remove(at: index)
        copy.insert(first, at: 0)
        return copy
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. Chrome Top Horizontal Quick Tiles
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            chromeTopTile(icon: "star", title: "Dấu trang", color: .blue) {
                                onFollowUp(.bookmarks)
                                dismiss()
                            }
                            chromeTopTile(icon: "clock.arrow.circlepath", title: "Nhật ký", color: .blue) {
                                onFollowUp(.history)
                                dismiss()
                            }
                            chromeTopTile(icon: "arrow.down.circle", title: "Tệp tải về", color: .blue) {
                                onFollowUp(.downloads)
                                dismiss()
                            }
                            chromeTopTile(icon: "person.crop.circle", title: "Chi tiết", color: .blue) {
                                onFollowUp(.profileDetail)
                                dismiss()
                            }
                            chromeTopTile(icon: "shield.checkered", title: "Test Leak", color: .purple) {
                                onOpenService("https://browserleaks.com/canvas")
                                dismiss()
                            }
                            chromeTopTile(icon: "doc.richtext", title: "Lưu PDF", color: .red) {
                                onFollowUp(.savePDF)
                                dismiss()
                            }
                            chromeTopTile(icon: "camera.viewfinder", title: "Full Page", color: .pink) {
                                onFollowUp(.snapshotPage)
                                dismiss()
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.top, 4)

                    // 2. Chrome Action Group 1 (Tab & Reload)
                    VStack(spacing: 0) {
                        chromeMenuRow(title: "Tải lại", icon: "arrow.clockwise") {
                            onFollowUp(.reloadPage)
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: "Thẻ mới", icon: "plus.circle") {
                            onNewTab()
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: "Thẻ ẩn danh mới", icon: "eyeglasses") {
                            onFollowUp(.incognito)
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: "Trang chủ Profile", icon: "house") {
                            onOpenService(profile.effectiveHomePage)
                            dismiss()
                        }
                    }
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 16)

                    // 3. Chrome Action Group 2 (Page & Privacy Tools)
                    VStack(spacing: 0) {
                        chromeMenuRow(title: "Chụp ảnh Full Page (Lưu vào Ảnh)", icon: "camera.viewfinder", tint: .blue) {
                            onFollowUp(.snapshotPage)
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: isBookmarked ? "Bỏ khỏi Dấu trang" : "Thêm vào Dấu trang", icon: isBookmarked ? "star.fill" : "star") {
                            onFollowUp(.toggleBookmark)
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: "Xoá dữ liệu duyệt web (Cookie & Cache)", icon: "trash", tint: .red) {
                            onFollowUp(.clearData)
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: profile.desktopMode ? "Chế độ Desktop (Đang bật)" : "Yêu cầu trang web dành cho máy tính", icon: "desktopcomputer", tint: profile.desktopMode ? .blue : .black.opacity(0.85)) {
                            onToggleDesktopMode()
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: "Tìm trong trang...", icon: "doc.text.magnifyingglass") {
                            onFollowUp(.findInPage)
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        HStack {
                            Text("Thu phóng văn bản (\(Int(zoom * 100))%)")
                                .font(.system(size: 15))
                                .foregroundColor(.black.opacity(0.85))
                            Spacer()
                            Stepper("", value: $zoom, in: 0.5...2.0, step: 0.1)
                                .labelsHidden()
                                .onChange(of: zoom) { newValue in
                                    onSetPageZoom(newValue)
                                }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 16)

                    // 4. Anti-Detect & Proxy Diagnostics
                    VStack(spacing: 0) {
                        chromeMenuRow(title: isTestingProxy ? "Đang kiểm tra Proxy..." : "Kiểm tra Proxy thoát", icon: "network", tint: .purple) {
                            runProxyCheck()
                        }
                        if !proxyResult.isEmpty {
                            Text(proxyResult)
                                .font(.footnote)
                                .foregroundColor(.gray)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.bottom, 10)
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: "Test Canvas / WebGL (BrowserLeaks)", icon: "shield.lefthalf.filled", tint: .purple) {
                            onOpenService("https://browserleaks.com/canvas")
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: "Test Rò rỉ IP / WebRTC (IPLeak)", icon: "antenna.radiowaves.left.and.right", tint: .orange) {
                            onOpenService("https://ipleak.net")
                            dismiss()
                        }
                    }
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 16)

                    // 5. Quick Services Pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(orderedServices, id: \.name) { service in
                                Button(action: {
                                    onOpenService(service.url)
                                    dismiss()
                                }) {
                                    HStack(spacing: 5) {
                                        Image(systemName: service.icon)
                                            .font(.system(size: 13))
                                        Text(service.name)
                                            .font(.system(size: 12, weight: .semibold))
                                            .lineLimit(1)
                                    }
                                    .foregroundColor(service.color)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.white)
                                    .clipShape(Capsule())
                                    .fixedSize()
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // 6. Back to Profiles & Backup
                    VStack(spacing: 0) {
                        chromeMenuRow(title: "Sao lưu / Phục hồi dữ liệu", icon: "externaldrive") {
                            onFollowUp(.backup)
                            dismiss()
                        }
                        Divider().padding(.leading, 16)
                        chromeMenuRow(title: "Về danh sách Profile", icon: "rectangle.grid.2x2", tint: .blue) {
                            onFollowUp(.backToList)
                            dismiss()
                        }
                    }
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
                .padding(.top, 12)
            }
            .background(Color(red: 0.94, green: 0.95, blue: 0.97).ignoresSafeArea())
            .navigationTitle("Menu — \(profile.name)")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Xong") { dismiss() })
        }
    }

    private func chromeTopTile(icon: String, title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(color)
                    .frame(width: 54, height: 54)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.03), radius: 2)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.black.opacity(0.8))
                    .lineLimit(1)
            }
            .frame(width: 64)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func chromeMenuRow(title: String, icon: String, tint: Color = Color(red: 0.12, green: 0.12, blue: 0.15), action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 15))
                    .foregroundColor(tint)
                Spacer()
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(tint.opacity(0.8))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func runProxyCheck() {
        isTestingProxy = true
        proxyResult = ""
        manager.testProxy(for: profile) { result in
            isTestingProxy = false
            switch result {
            case .success(let ip):
                proxyResult = profile.proxy.isEmpty
                    ? "Profile chưa đặt proxy — IP trực tiếp của máy: \(ip)"
                    : "IP thoát qua proxy (\(profile.proxyType.uppercased())): \(ip)"
            case .failure(let error):
                proxyResult = "Proxy lỗi: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Tab Overview Sheet (v3.1)

struct TabOverviewSheet: View {
    @ObservedObject var manager: ProfileManager
    let profile: Profile
    let onSelectTab: (BrowserTab) -> Void
    let onNewTab: () -> Void
    @Environment(\.dismiss) var dismiss

    private var liveProfile: Profile {
        manager.profiles.first(where: { $0.id == profile.id }) ?? profile
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(liveProfile.tabs) { tab in
                        ZStack(alignment: .topTrailing) {
                            Button(action: {
                                onSelectTab(tab)
                                dismiss()
                            }) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(tab.title.isEmpty ? (URL(string: tab.url)?.host ?? tab.url) : tab.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                    Text(tab.url)
                                        .font(.system(size: 11))
                                        .foregroundColor(.blue)
                                        .lineLimit(2)
                                    if tab.id == liveProfile.activeTabId {
                                        Text("Đang mở")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.green)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.black.opacity(0.05))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(PlainButtonStyle())

                            Button(action: {
                                manager.closeTab(profileId: profile.id, tabId: tab.id)
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundColor(.gray)
                            }
                            .offset(x: 6, y: -6)
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Tab của \(profile.name) (\(liveProfile.tabs.count))")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(
                leading: Button("Đóng tất cả tab") {
                    // Manager guarantees the profile never ends up with
                    // zero tabs: it creates one fresh home-page tab.
                    manager.closeAllTabs(profileId: profile.id)
                    if let fresh = liveProfile.tabs.first {
                        onSelectTab(fresh)
                    }
                    dismiss()
                }
                .foregroundColor(.red),
                trailing: HStack {
                    Button(action: {
                        onNewTab()
                        dismiss()
                    }) {
                        Image(systemName: "plus")
                    }
                    Button("Đóng") { dismiss() }
                }
            )
        }
    }
}

// MARK: - Downloads (v3.1)

/// One downloaded (or downloading) file. Metadata is persisted in
/// UserDefaults so the list survives relaunches; the file itself lives
/// in the owning profile's own folder:
/// Documents/Profiles/<profile UUID>/Downloads/<file name>
/// `relativePath` is stored relative to the Documents directory because
/// the app container path can change between installs/launches.
public struct DownloadItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var profileId: UUID
    public var fileName: String
    public var sourceUrl: String
    /// "downloading" | "completed" | "failed" | "cancelled"
    public var status: String
    public var progress: Double
    public var relativePath: String?
    public var createdAt: Date
    public var errorMessage: String?
}

/// Shared download engine (singleton — chosen to avoid rewiring the
/// whole view tree; every tab's coordinator hands its WKDownloads here).
/// Downloads keep running in the profile's own web view/data store, so
/// they inherit that profile's proxy + login session.
public final class DownloadsManager: NSObject, ObservableObject, WKDownloadDelegate {
    public static let shared = DownloadsManager()

    @Published public private(set) var items: [DownloadItem] = []

    private var downloadsByItemId: [UUID: WKDownload] = [:]
    private var itemIdByDownload: [ObjectIdentifier: UUID] = [:]
    private var progressObservations: [UUID: NSKeyValueObservation] = [:]
    private let storageKey = "ocs_long_at_downloads_v1"

    public var activeCount: Int {
        items.filter { $0.status == "downloading" }.count
    }

    private override init() {
        super.init()
        loadItems()
    }

    // MARK: Registration from the tab coordinators

    public func register(_ download: WKDownload, profileId: UUID) {
        download.delegate = self
        let sourceUrl = download.originalRequest?.url
        let item = DownloadItem(
            id: UUID(),
            profileId: profileId,
            fileName: sourceUrl?.lastPathComponent.isEmpty == false ? sourceUrl!.lastPathComponent : "file",
            sourceUrl: sourceUrl?.absoluteString ?? "",
            status: "downloading",
            progress: 0,
            relativePath: nil,
            createdAt: Date(),
            errorMessage: nil
        )
        items.insert(item, at: 0)
        downloadsByItemId[item.id] = download
        itemIdByDownload[ObjectIdentifier(download)] = item.id
        progressObservations[item.id] = download.progress.observe(\.fractionCompleted, options: [.new]) { [weak self] progress, _ in
            DispatchQueue.main.async {
                self?.updateProgress(itemId: item.id, value: progress.fractionCompleted)
            }
        }
        saveItems()
    }

    // MARK: WKDownloadDelegate

    public func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        guard let itemId = itemIdByDownload[ObjectIdentifier(download)],
              let index = items.firstIndex(where: { $0.id == itemId }) else {
            completionHandler(nil)
            return
        }
        let profileId = items[index].profileId
        guard let directory = downloadsDirectory(for: profileId) else {
            completionHandler(nil)
            return
        }
        // De-duplicate: "file.pdf", "file (2).pdf", "file (3).pdf", ...
        let baseName = (suggestedFilename as NSString).deletingPathExtension
        let ext = (suggestedFilename as NSString).pathExtension
        var candidate = suggestedFilename
        var counter = 2
        while FileManager.default.fileExists(atPath: directory.appendingPathComponent(candidate).path) {
            candidate = ext.isEmpty ? "\(baseName) (\(counter))" : "\(baseName) (\(counter)).\(ext)"
            counter += 1
        }
        items[index].fileName = candidate
        items[index].relativePath = "Profiles/\(profileId.uuidString)/Downloads/\(candidate)"
        saveItems()
        completionHandler(directory.appendingPathComponent(candidate))
    }

    public func downloadDidFinish(_ download: WKDownload) {
        guard let itemId = itemIdByDownload[ObjectIdentifier(download)],
              let index = items.firstIndex(where: { $0.id == itemId }) else { return }
        items[index].status = "completed"
        items[index].progress = 1.0
        cleanup(download: download, itemId: itemId)
        saveItems()
    }

    public func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        guard let itemId = itemIdByDownload[ObjectIdentifier(download)],
              let index = items.firstIndex(where: { $0.id == itemId }) else { return }
        // Cancel is a plain cancel (no resume data kept) — see cancel(itemId:).
        if (error as NSError).code == NSURLErrorCancelled {
            items[index].status = "cancelled"
        } else {
            items[index].status = "failed"
            items[index].errorMessage = error.localizedDescription
        }
        cleanup(download: download, itemId: itemId)
        saveItems()
    }

    // MARK: User actions

    /// Plain cancel: the partial file is discarded and the download
    /// cannot be resumed (resume data is intentionally not kept — the
    /// simple, predictable behaviour).
    public func cancel(itemId: UUID) {
        downloadsByItemId[itemId]?.cancel()
        if let index = items.firstIndex(where: { $0.id == itemId }) {
            items[index].status = "cancelled"
            saveItems()
        }
    }

    /// Deleting an entry also deletes its file (what can be created can
    /// be deleted — the app-wide CRUD rule).
    public func delete(itemId: UUID) {
        if let download = downloadsByItemId[itemId] {
            download.cancel()
            cleanup(download: download, itemId: itemId)
        }
        if let item = items.first(where: { $0.id == itemId }), let url = fileURL(for: item) {
            try? FileManager.default.removeItem(at: url)
        }
        items.removeAll(where: { $0.id == itemId })
        saveItems()
    }

    public func fileURL(for item: DownloadItem) -> URL? {
        guard let relativePath = item.relativePath,
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        return documents.appendingPathComponent(relativePath)
    }

    // MARK: Internals

    private func downloadsDirectory(for profileId: UUID) -> URL? {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        // Same per-profile folder scheme as
        // ProfileManager.profileFilesDirectory(for:).
        let dir = documents
            .appendingPathComponent("Profiles", isDirectory: true)
            .appendingPathComponent(profileId.uuidString, isDirectory: true)
            .appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func updateProgress(itemId: UUID, value: Double) {
        guard let index = items.firstIndex(where: { $0.id == itemId }) else { return }
        items[index].progress = value
    }

    private func cleanup(download: WKDownload, itemId: UUID) {
        downloadsByItemId.removeValue(forKey: itemId)
        itemIdByDownload.removeValue(forKey: ObjectIdentifier(download))
        progressObservations[itemId]?.invalidate()
        progressObservations.removeValue(forKey: itemId)
    }

    private func saveItems() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func loadItems() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([DownloadItem].self, from: data) else {
            return
        }
        // Anything still marked "downloading" at launch was interrupted
        // by the app closing — WKDownload does not survive relaunches.
        items = decoded.map { item in
            var item = item
            if item.status == "downloading" {
                item.status = "failed"
                item.errorMessage = "Bị gián đoạn vì app đã đóng."
            }
            return item
        }
    }
}

// MARK: - Downloads Sheet (v3.1)

struct DownloadsSheet: View {
    @ObservedObject var manager: ProfileManager
    @ObservedObject private var downloads = DownloadsManager.shared
    @Environment(\.dismiss) var dismiss
    @State private var shareURL: URL? = nil
    @State private var showingShare: Bool = false

    var body: some View {
        NavigationView {
            List {
                if downloads.items.isEmpty {
                    Text("Chưa có file nào được tải. Bấm vào link tải file trong trình duyệt của một profile, file sẽ về thư mục riêng của profile đó.")
                        .foregroundColor(.gray)
                        .padding()
                } else {
                    ForEach(downloads.items) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(item.fileName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .lineLimit(1)
                                Spacer()
                                statusLabel(for: item)
                            }
                            Text("Profile: \(profileName(for: item)) • \(item.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundColor(.gray)
                                .lineLimit(1)
                            if item.status == "downloading" {
                                HStack(spacing: 10) {
                                    ProgressView(value: item.progress, total: 1.0)
                                    Text("\(Int(item.progress * 100))%")
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                    Button("Huỷ") {
                                        downloads.cancel(itemId: item.id)
                                    }
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.red)
                                }
                            }
                            if let error = item.errorMessage, item.status == "failed" {
                                Text(error)
                                    .font(.caption)
                                    .foregroundColor(.red)
                                    .lineLimit(2)
                            }
                            if item.status == "completed" {
                                Button("Mở / Chia sẻ file") {
                                    if let url = downloads.fileURL(for: item) {
                                        shareURL = url
                                        showingShare = true
                                    }
                                }
                                .font(.caption.weight(.semibold))
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            downloads.delete(itemId: downloads.items[index].id)
                        }
                    }
                }
            }
            .navigationTitle("Tải xuống")
            .navigationBarItems(trailing: Button("Đóng") { dismiss() })
            .sheet(isPresented: $showingShare) {
                if let url = shareURL {
                    ShareSheet(activityItems: [url])
                }
            }
        }
    }

    private func profileName(for item: DownloadItem) -> String {
        manager.profiles.first(where: { $0.id == item.profileId })?.name ?? "Profile đã xoá"
    }

    @ViewBuilder
    private func statusLabel(for item: DownloadItem) -> some View {
        switch item.status {
        case "downloading":
            Text("Đang tải").font(.caption.weight(.bold)).foregroundColor(.blue)
        case "completed":
            Text("Hoàn tất").font(.caption.weight(.bold)).foregroundColor(.green)
        case "cancelled":
            Text("Đã huỷ").font(.caption.weight(.bold)).foregroundColor(.gray)
        default:
            Text("Lỗi").font(.caption.weight(.bold)).foregroundColor(.red)
        }
    }
}

// MARK: - Incognito Browser Sheet (v3.1)
//
// A throwaway mini-browser (address bar + web view only). This is the
// ONE place in the app that uses WKWebsiteDataStore.nonPersistent():
// the sheet belongs to NO profile, and closing it destroys every
// cookie/cache/localStorage it collected. Nothing is written to any
// profile's history, bookmarks or tabs.
struct IncognitoBrowserSheet: View {
    @Environment(\.dismiss) var dismiss
    @State private var urlText: String = "https://www.google.com"

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "eyeglasses")
                        .foregroundColor(.gray)
                    TextField(
                        "",
                        text: $urlText,
                        prompt: Text("Nhập URL...").foregroundColor(.gray)
                    )
                        .font(.system(size: 13))
                        .foregroundColor(Color(red: 0.08, green: 0.08, blue: 0.12))
                        .tint(.blue)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .keyboardType(.URL)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.05))

                IncognitoWebView(urlString: urlText)
            }
            .navigationTitle("Tab ẩn danh (đóng là mất hết)")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Đóng") { dismiss() })
        }
    }
}

private struct IncognitoWebView: UIViewRepresentable {
    let urlString: String

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Ephemeral store: the ONLY nonPersistent() in the app, by design
        // (see the sheet's comment). It is not attached to any profile.
        config.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: config)
        // Same Safari UA rule as the profile tabs, so pages behave.
        webView.customUserAgent = AppSettings.default.defaultUserAgent
        if let url = URL(string: normalized(urlString)) {
            webView.load(URLRequest(url: url))
        }
        context.coordinator.webView = webView
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        // Reload only when the user committed a DIFFERENT address.
        let target = normalized(urlString)
        if let targetUrl = URL(string: target), uiView.url?.absoluteString != target {
            uiView.load(URLRequest(url: targetUrl))
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator {
        weak var webView: WKWebView?
    }

    private func normalized(_ text: String) -> String {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.lowercased().hasPrefix("http://") || clean.lowercased().hasPrefix("https://") {
            return clean
        }
        if clean.contains(".") && !clean.contains(" ") {
            return "https://" + clean
        }
        let query = clean.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? clean
        return "https://www.google.com/search?q=\(query)"
    }
}

// MARK: - Ad blocking rule list (WKContentRuleList)

enum AdBlockRules {
    static let identifier = "ocsBrowserAdBlockV1"

    /// Basic third-party ad/tracker domain block list. This is a starter set
    /// of well-known ad networks, not a full EasyList replacement.
    static let rulesJSON = """
    [
      {
        "trigger": {
          "url-filter": ".*",
          "load-type": ["third-party"],
          "if-domain": [
            "*doubleclick.net", "*googlesyndication.com", "*googleadservices.com",
            "*google-analytics.com", "*adnxs.com", "*adsrvr.org",
            "*amazon-adsystem.com", "*scorecardresearch.com", "*moatads.com",
            "*pubmatic.com", "*rubiconproject.com", "*openx.net",
            "*casalemedia.com", "*taboola.com", "*outbrain.com",
            "*smartadserver.com", "*adform.net", "*criteo.com",
            "*advertising.com", "*adsafeprotected.com"
          ]
        },
        "action": { "type": "block" }
      }
    ]
    """

    static func install(into controller: WKUserContentController, completion: @escaping () -> Void) {
        guard let store = WKContentRuleListStore.default() else {
            completion()
            return
        }
        store.lookUpContentRuleList(forIdentifier: identifier) { list, _ in
            if let list = list {
                controller.add(list)
                completion()
            } else {
                store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: rulesJSON) { compiled, _ in
                    if let compiled = compiled {
                        controller.add(compiled)
                    }
                    completion()
                }
            }
        }
    }
}
