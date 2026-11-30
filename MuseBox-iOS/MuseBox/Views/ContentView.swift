import SwiftUI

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
            // Switch between MultiBox Grid (Image 1) and Go Mobile List (Image 2)
            if manager.settings.viewMode == .grid {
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
