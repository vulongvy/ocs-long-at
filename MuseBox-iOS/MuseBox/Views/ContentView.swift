import SwiftUI
import WebKit

public struct ContentView: View {
    @StateObject private var manager = ProfileManager()
    @State private var activeProfileForBrowser: Profile? = nil
    @State private var showingAddSheet: Bool = false
    @State private var showingBatchSheet: Bool = false
    @State private var showingSettingsSheet: Bool = false
    // v3.1: Face ID / passcode app lock
    @State private var isUnlocked: Bool = false
    @State private var isAuthenticating: Bool = false
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    /// The lock only engages when the user turned it on AND the device
    /// can actually authenticate (otherwise the owner would be locked
    /// out of their own app — the toggle self-disables in that case).
    private var lockEnabled: Bool {
        manager.settings.lockAppWithBiometrics && AppLockHelper.isAuthenticationAvailable()
    }

    public var body: some View {
        ZStack {
            // Live Server Mode (OTA dev without rebuild) vs Native Views
            if manager.settings.useLiveServerMode && !manager.settings.localServerIP.isEmpty {
                LiveServerView(manager: manager)
            } else if manager.settings.viewMode == .grid {
                GridView(
                    manager: manager,
                    activeProfileForBrowser: $activeProfileForBrowser,
                    showingAddSheet: $showingAddSheet,
                    showingBatchSheet: $showingBatchSheet,
                    showingSettingsSheet: $showingSettingsSheet
                )
            } else {
                ListView(
                    manager: manager,
                    activeProfileForBrowser: $activeProfileForBrowser,
                    showingAddSheet: $showingAddSheet,
                    showingSettingsSheet: $showingSettingsSheet
                )
            }

            // v3.1: lock screen covers everything until authenticated.
            if lockEnabled && !isUnlocked {
                lockScreen
            }
        }
        // Full screen browser when a profile is opened
        .fullScreenCover(item: $activeProfileForBrowser) { profile in
            BrowserView(
                manager: manager,
                currentProfile: Binding(
                    get: {
                        manager.profiles.first(where: { $0.id == profile.id }) ?? profile
                    },
                    set: { updated in
                        manager.updateProfile(updated)
                    }
                )
            )
        }
        // Add single profile sheet
        .sheet(isPresented: $showingAddSheet) {
            AddProfileSheet(manager: manager)
        }
        // Batch create sheet (e.g. create 24 profiles at once)
        .sheet(isPresented: $showingBatchSheet) {
            BatchCreateSheet(manager: manager)
        }
        // Settings sheet
        .sheet(isPresented: $showingSettingsSheet) {
            SettingsSheet(manager: manager)
        }
        // v3.1: quick-open deep link — ocsbrowser://profile/<uuid> opens
        // that profile's browser directly (used by the "Tạo lối tắt mở
        // nhanh" share action in the profile detail sheet).
        .onOpenURL { url in
            handleDeepLink(url)
        }
        .onAppear {
            if lockEnabled && !isUnlocked {
                authenticate()
            }
        }
        .onChange(of: scenePhase) { phase in
            // v3.4 (per Antigravity review): persist any debounced
            // profile changes the moment the app leaves the foreground —
            // whether or not the App Lock is enabled, so nothing inside
            // the 0.5s save window is lost if the user swipes the app
            // away right after a change.
            if phase == .background {
                manager.flushPendingSave()
            }
            guard lockEnabled else { return }
            if phase == .background {
                // Re-lock as soon as the app leaves the foreground.
                isUnlocked = false
            } else if phase == .active && !isUnlocked {
                authenticate()
            }
        }
    }

    private var lockScreen: some View {
        ZStack {
            Color(red: 0.94, green: 0.95, blue: 0.98)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 52))
                    .foregroundColor(.blue)
                Text("OCS Browser đang khoá")
                    .font(.system(size: 18, weight: .bold))
                Text("Xác thực Face ID / Touch ID / mã máy để tiếp tục.")
                    .font(.system(size: 13))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                Button(action: { authenticate() }) {
                    Text(isAuthenticating ? "Đang xác thực..." : "Mở khoá")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 11)
                        .background(Color.blue)
                        .clipShape(Capsule())
                }
                .disabled(isAuthenticating)
            }
        }
    }

    private func authenticate() {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        AppLockHelper.authenticate(reason: "Mở khoá OCS Browser") { success in
            isAuthenticating = false
            if success {
                isUnlocked = true
            }
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "ocsbrowser",
              url.host?.lowercased() == "profile",
              let idString = url.pathComponents.dropFirst().first,
              let uuid = UUID(uuidString: idString),
              let profile = manager.profiles.first(where: { $0.id == uuid }) else {
            return
        }
        activeProfileForBrowser = profile
    }
}

// MARK: - Live Server View (OTA dev without IPA rebuild)
struct LiveServerView: View {
    @ObservedObject var manager: ProfileManager
    @State private var reloadToken: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            // Live Server Controls Bar
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                    Text("LIVE: \(manager.settings.localServerIP)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.black.opacity(0.85))
                        .lineLimit(1)
                }

                Spacer()

                Button(action: { reloadToken += 1 }) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                        Text("Tải lại")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.blue)
                    .clipShape(Capsule())
                }

                Button(action: {
                    manager.settings.useLiveServerMode = false
                    manager.persistSettings()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "iphone")
                        Text("Về Native")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.black.opacity(0.75))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.08))
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.white)
            .shadow(color: .black.opacity(0.04), radius: 2)

            // Webview
            LiveServerWebView(url: manager.formatServerUrl(manager.settings.localServerIP), reloadToken: reloadToken)
        }
    }
}

struct LiveServerWebView: UIViewRepresentable {
    let url: String
    let reloadToken: Int

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let webView = WKWebView(frame: .zero, configuration: config)
        if let targetUrl = URL(string: url) {
            webView.load(URLRequest(url: targetUrl))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastReloadToken != reloadToken {
            context.coordinator.lastReloadToken = reloadToken
            if let targetUrl = URL(string: url) {
                uiView.load(URLRequest(url: targetUrl))
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator {
        var lastReloadToken: Int = 0
    }
}
