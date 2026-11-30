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
                .padding(.bottom, 12)
                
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

                                Button(action: {
                                    manager.batchCreateProfiles(prefix: "Muse", count: 20, group: "Muse AI")
                                }) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "square.stack.3d.up.fill")
                                        Text("Tạo nhanh 20 Muse mẫu")
                                            .fontWeight(.semibold)
                                    }
                                    .foregroundColor(.blue)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(Color.blue.opacity(0.12))
                                    .clipShape(Capsule())
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 70)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(manager.filteredProfiles) { profile in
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
        .onAppear {
            manager.refreshAllLoginStatuses()
        }
    }
}

// Single Card View matching Image 1
public struct ProfileCardView: View {
    public let profile: Profile
    public let loginStatus: LoginStatus?
    public let onTap: () -> Void
    public let onLongPress: () -> Void

    private var statusColor: Color {
        guard let status = loginStatus, status.checkedAt != nil else { return .green }
        return status.facebook ? .green : .red
    }

    private var statusText: String {
        guard let status = loginStatus, status.checkedAt != nil else { return "Acti" }
        return status.facebook ? "FB ĐN" : "Chưa ĐN"
    }

    public var body: some View {
        Button(action: onTap) {
            VStack(spacing: 6) {
                Spacer(minLength: 4)
                
                // OCS Logo Oval Badge matching Image 1
                ZStack {
                    Capsule()
                        .stroke(Color(red: 0.05, green: 0.45, blue: 0.75), lineWidth: 2)
                        .frame(width: 44, height: 28)
                    Text("ocs")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(Color(red: 0.05, green: 0.45, blue: 0.75))
                }
                .frame(height: 38)
                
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
