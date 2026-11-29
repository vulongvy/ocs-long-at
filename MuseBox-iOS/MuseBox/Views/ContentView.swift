import SwiftUI

public struct ContentView: View {
    @StateObject private var manager = ProfileManager()
    @State private var activeProfileForBrowser: Profile? = nil
    @State private var showingAddSheet: Bool = false
    @State private var showingBatchSheet: Bool = false
    @State private var showingSettingsSheet: Bool = false
    
    public init() {}
    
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
    }
}
