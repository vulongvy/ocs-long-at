import SwiftUI

public struct GridView: View {
    @ObservedObject var manager: ProfileManager
    @Binding var activeProfileForBrowser: Profile?
    @Binding var showingAddSheet: Bool
    @Binding var showingBatchSheet: Bool
    @Binding var showingSettingsSheet: Bool
    @State private var profileToEdit: Profile? = nil
    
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
                        
                        Text("OCS LONG AT")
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
                .padding(.bottom, 12)
                
                // Grid of Profiles
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(manager.filteredProfiles) { profile in
                            ProfileCardView(
                                profile: profile,
                                onTap: {
                                    activeProfileForBrowser = profile
                                },
                                onLongPress: {
                                    profileToEdit = profile
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 100) // Padding for floating + button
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
    }
}

// Single Card View matching Image 1
public struct ProfileCardView: View {
    public let profile: Profile
    public let onTap: () -> Void
    public let onLongPress: () -> Void
    
    public var body: some View {
        Button(action: onTap) {
            VStack(spacing: 6) {
                Spacer(minLength: 4)
                
                // Iconic cursive "M" stylized logo
                Text("m")
                    .font(.system(size: 38, weight: .bold, design: .serif))
                    .italic()
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.blue, Color(red: 0.1, green: 0.5, blue: 0.95)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 42)
                
                // Profile Name
                Text(profile.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.black.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                
                // Status dot (🟢 Xanh: Đã ĐN FB | 🔴 Đỏ: Chưa ĐN FB)
                HStack(spacing: 4) {
                    Circle()
                        .fill(profile.fbLoggedIn ? Color.green : Color.red)
                        .frame(width: 6, height: 6)
                    
                    Text(profile.fbLoggedIn ? "Đã ĐN" : "Chưa ĐN")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(profile.fbLoggedIn ? .green : .red)
                }
                
                Spacer(minLength: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 104)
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
