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
    @State private var webViewRef: WKWebView? = nil
    @State private var showingQuickSwitcher: Bool = false
    @State private var showingActionAlert: Bool = false
    @State private var alertMessage: String = ""
    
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
    
    public var body: some View {
        VStack(spacing: 0) {
            // Top App Bar
            HStack(spacing: 8) {
                // Back to Profiles list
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
                
                // Profile Indicator Badge with Quick Switcher Menu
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
                                webViewRef?.reload()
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
                
                // Action Menu
                Button(action: {
                    webViewRef?.reload()
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.black.opacity(0.7))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white)
            
            // Address & Search Bar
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
            
            // Loading Progress Bar
            if isLoading {
                ProgressView(value: estimatedProgress, total: 1.0)
                    .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                    .frame(height: 2)
            } else {
                Divider()
            }
            
            // Dedicated Isolated WKWebView
            IsolatedWebViewRepresentable(
                profile: currentProfile,
                manager: manager,
                canGoBack: $canGoBack,
                canGoForward: $canGoForward,
                isLoading: $isLoading,
                estimatedProgress: $estimatedProgress,
                currentUrlString: $urlString,
                webViewRef: $webViewRef
            )
            .id(currentProfile.id) // Re-instantiate when profile changes to guarantee fresh isolated data store
            
            // Bottom Quick Target Switcher Bar (Muse.ai, Facebook, YouTube)
            HStack(spacing: 12) {
                // Navigation controls
                HStack(spacing: 16) {
                    Button(action: { webViewRef?.goBack() }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(canGoBack ? .blue : .gray.opacity(0.4))
                    }
                    .disabled(!canGoBack)
                    
                    Button(action: { webViewRef?.goForward() }) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(canGoForward ? .blue : .gray.opacity(0.4))
                    }
                    .disabled(!canGoForward)
                }
                .padding(.leading, 8)
                
                Spacer()
                
                // 3 Main Quick Service Buttons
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
        .alert(isPresented: $showingActionAlert) {
            Alert(title: Text("Thông báo"), message: Text(alertMessage), dismissButton: .default(Text("OK")))
        }
    }
    
    private func navigateToUrlString(_ text: String) {
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return }
        if !clean.lowercased().hasPrefix("http://") && !clean.lowercased().hasPrefix("https://") {
            if clean.contains(".") && !clean.contains(" ") {
                clean = "https://" + clean
            } else {
                // Search Google
                let query = clean.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? clean
                clean = "https://www.google.com/search?q=\(query)"
            }
        }
        urlString = clean
        currentProfile.lastVisitedUrl = clean
        manager.updateProfile(currentProfile)
        
        if let url = URL(string: clean) {
            webViewRef?.load(URLRequest(url: url))
        }
    }
    
    private func switchToProfile(_ profile: Profile) {
        currentProfile = profile
        urlString = profile.lastVisitedUrl
    }
}

// MARK: - Isolated WKWebView Representable
struct IsolatedWebViewRepresentable: UIViewRepresentable {
    let profile: Profile
    let manager: ProfileManager
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var isLoading: Bool
    @Binding var estimatedProgress: Double
    @Binding var currentUrlString: String
    @Binding var webViewRef: WKWebView?
    
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        
        // Assign the profile's dedicated data store (Cookies, Storage, Cache completely isolated!)
        config.websiteDataStore = manager.websiteDataStore(for: profile)
        config.allowsInlineMediaPlayback = true
        
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        
        // Custom user-agent if specified
        if !profile.userAgent.isEmpty {
            webView.customUserAgent = profile.userAgent
        }
        
        // KVO Observers
        context.coordinator.setupObservers(for: webView)
        
        DispatchQueue.main.async {
            self.webViewRef = webView
        }
        
        // Load initial URL
        if let initialURL = URL(string: profile.lastVisitedUrl) {
            webView.load(URLRequest(url: initialURL))
        }
        
        return webView
    }
    
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, WKNavigationDelegate {
        var parent: IsolatedWebViewRepresentable
        var observers: [NSKeyValueObservation] = []
        
        init(_ parent: IsolatedWebViewRepresentable) {
            self.parent = parent
        }
        
        func setupObservers(for webView: WKWebView) {
            observers.append(
                webView.observe(\.canGoBack, options: .new) { [weak self] webView, _ in
                    DispatchQueue.main.async { self?.parent.canGoBack = webView.canGoBack }
                }
            )
            observers.append(
                webView.observe(\.canGoForward, options: .new) { [weak self] webView, _ in
                    DispatchQueue.main.async { self?.parent.canGoForward = webView.canGoForward }
                }
            )
            observers.append(
                webView.observe(\.isLoading, options: .new) { [weak self] webView, _ in
                    DispatchQueue.main.async { self?.parent.isLoading = webView.isLoading }
                }
            )
            observers.append(
                webView.observe(\.estimatedProgress, options: .new) { [weak self] webView, _ in
                    DispatchQueue.main.async { self?.parent.estimatedProgress = webView.estimatedProgress }
                }
            )
            observers.append(
                webView.observe(\.url, options: .new) { [weak self] webView, _ in
                    if let url = webView.url?.absoluteString {
                        DispatchQueue.main.async {
                            self?.parent.currentUrlString = url
                            var updated = self?.parent.profile
                            updated?.lastVisitedUrl = url
                            if let up = updated {
                                self?.parent.manager.updateProfile(up)
                                self?.parent.manager.logHistory(profileId: up.id, url: url, title: webView.title ?? "")
                            }
                        }
                    }
                }
            )
        }
        
        deinit {
            observers.forEach { $0.invalidate() }
        }
    }
}
