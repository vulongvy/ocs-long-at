import SwiftUI
import WebKit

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

    // Quick services requested by the user
    private let targetServices = [
        (name: "Muse.ai", url: "https://muse.ai", icon: "waveform.circle.fill", color: Color.purple),
        (name: "Facebook", url: "https://m.facebook.com", icon: "bubble.left.and.bubble.right.fill", color: Color.blue),
        (name: "YouTube", url: "https://m.youtube.com", icon: "play.rectangle.fill", color: Color.red)
    ]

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

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            addressBar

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
                        webViewRefs: $webViewRefs
                    )
                    // Proxy / UA / utility changes must recreate the web view:
                    // WebKit only applies proxyConfigurations + content rules
                    // to web content processes created after they are set.
                    .id("\(tab.id.uuidString)|\(liveProfile.proxy)|\(liveProfile.userAgent)|\(liveProfile.adBlockEnabled)|\(liveProfile.darkModeEnabled)|\(webViewGeneration)")
                    .opacity(tab.id == activeTabId ? 1 : 0)
                    .allowsHitTesting(tab.id == activeTabId)
                }
            }

            bottomBar
        }
        .alert(isPresented: $showingActionAlert) {
            Alert(title: Text("Thông báo"), message: Text(alertMessage), dismissButton: .default(Text("OK")))
        }
        .onAppear {
            let tab = manager.ensureTabs(for: liveProfile)
            activeTabId = tab.id
            urlString = tab.url
            manager.refreshLoginStatus(for: liveProfile)
        }
        .onChange(of: currentProfile.id) { _ in
            // Switched profile from the quick menu: reset to its own tabs.
            let tab = manager.ensureTabs(for: liveProfile)
            activeTabId = tab.id
            urlString = tab.url
            webViewRefs = [:]
        }
    }

    // MARK: - Bars

    private var topBar: some View {
        HStack(spacing: 8) {
            Button(action: { dismiss() }) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                    Text("Quay lại")
                        .font(.system(size: 14))
                }
                .foregroundColor(.blue)
            }

            Spacer()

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
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                    Text(currentProfile.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.black.opacity(0.85))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.gray)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.06))
                .clipShape(Capsule())
            }

            Spacer()

            Button(action: {
                withAnimation { showingFindBar.toggle() }
            }) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.black.opacity(0.7))
            }

            Button(action: {
                activeWebView?.reload()
            }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.black.opacity(0.7))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.white)
    }

    private var addressBar: some View {
        HStack(spacing: 8) {
            HStack {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.green)

                TextField("Nhập URL hoặc tìm kiếm...", text: $urlString, onCommit: {
                    navigateToUrlString(urlString)
                })
                .font(.system(size: 13))
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .keyboardType(.URL)

                if !urlString.isEmpty {
                    Button(action: { urlString = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color(red: 0.94, green: 0.94, blue: 0.96))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            Button(action: {
                navigateToUrlString(urlString)
            }) {
                Text("Đi")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.blue)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
        .background(Color.white)
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(liveProfile.tabs) { tab in
                    HStack(spacing: 6) {
                        Button(action: {
                            activeTabId = tab.id
                            manager.setActiveTab(profileId: liveProfile.id, tabId: tab.id)
                            urlString = tab.url
                        }) {
                            Text(tab.title.isEmpty ? (URL(string: tab.url)?.host ?? tab.url) : tab.title)
                                .font(.system(size: 12, weight: tab.id == activeTabId ? .bold : .regular))
                                .lineLimit(1)
                                .frame(maxWidth: 110)
                                .foregroundColor(tab.id == activeTabId ? .white : .black.opacity(0.75))
                        }

                        Button(action: {
                            closeTab(tab)
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(tab.id == activeTabId ? .white : .gray)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(tab.id == activeTabId ? Color.blue : Color.black.opacity(0.06))
                    .clipShape(Capsule())
                }

                Button(action: {
                    let tab = manager.addTab(to: liveProfile.id, url: liveProfile.lastVisitedUrl)
                    activeTabId = tab.id
                    urlString = tab.url
                }) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.blue)
                        .padding(7)
                        .background(Color.blue.opacity(0.12))
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .background(Color.white)
    }

    private var findBar: some View {
        HStack(spacing: 8) {
            TextField("Tìm trong trang...", text: $findText, onCommit: { runFind() })
                .font(.system(size: 13))
                .autocapitalization(.none)
                .disableAutocorrection(true)

            if !findMessage.isEmpty {
                Text(findMessage)
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            }

            Button("Tìm") { runFind() }
                .font(.system(size: 13, weight: .semibold))

            Button(action: {
                showingFindBar = false
                findMessage = ""
            }) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.gray)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(red: 0.97, green: 0.97, blue: 0.99))
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 16) {
                Button(action: { activeWebView?.goBack() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(canGoBack ? .blue : .gray.opacity(0.4))
                }
                .disabled(!canGoBack)

                Button(action: { activeWebView?.goForward() }) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(canGoForward ? .blue : .gray.opacity(0.4))
                }
                .disabled(!canGoForward)
            }
            .padding(.leading, 8)

            Spacer()

            ForEach(targetServices, id: \.name) { service in
                Button(action: {
                    navigateToUrlString(service.url)
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: service.icon)
                            .font(.system(size: 13))
                        Text(service.name)
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(service.color)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(service.color.opacity(0.1))
                    .clipShape(Capsule())
                }
            }

            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white)
        .shadow(color: .black.opacity(0.04), radius: 3, y: -2)
    }

    // MARK: - Actions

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
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return }
        if !clean.lowercased().hasPrefix("http://") && !clean.lowercased().hasPrefix("https://") {
            if clean.contains(".") && !clean.contains(" ") {
                clean = "https://" + clean
            } else {
                let query = clean.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? clean
                clean = "https://www.google.com/search?q=\(query)"
            }
        }
        urlString = clean

        if let url = URL(string: clean) {
            activeWebView?.load(URLRequest(url: url))
        }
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

    var isActiveTab: Bool { activeTabId == tab.id }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()

        // The profile's OWN data store — proxy is applied inside
        // ProfileManager.websiteDataStore(for:) via proxyConfigurations.
        config.websiteDataStore = manager.websiteDataStore(for: profile)
        config.allowsInlineMediaPlayback = true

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

        if !profile.userAgent.isEmpty {
            webView.customUserAgent = profile.userAgent
        }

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

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.invalidateObservers()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, WKNavigationDelegate {
        var parent: TabWebViewRepresentable
        var observers: [NSKeyValueObservation] = []

        init(_ parent: TabWebViewRepresentable) {
            self.parent = parent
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
                    DispatchQueue.main.async { self.parent.estimatedProgress = webView.estimatedProgress }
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
                            self.parent.manager.logHistory(profileId: self.parent.profile.id, url: url, title: title)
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
