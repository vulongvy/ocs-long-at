import SwiftUI
import UniformTypeIdentifiers

// MARK: - Profile History Sheet
public struct ProfileHistorySheet: View {
    @ObservedObject var manager: ProfileManager
    public let profile: Profile
    @Environment(\.dismiss) var dismiss
    public let onSelectUrl: (String) -> Void
    
    public var body: some View {
        NavigationView {
            List {
                if profile.history.isEmpty {
                    Text("Chưa có lịch sử duyệt web nào cho \(profile.name).")
                        .foregroundColor(.gray)
                        .padding()
                } else {
                    ForEach(profile.history) { item in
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
                }
            }
            .navigationTitle("Lịch sử: \(profile.name)")
            .navigationBarItems(
                leading: Button("Xoá hết") {
                    manager.clearHistory(for: profile.id)
                }
                .foregroundColor(.red)
                .disabled(profile.history.isEmpty),
                trailing: Button("Đóng") { dismiss() }
            )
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
    
    public var body: some View {
        NavigationView {
            Form {
                Section(header: Text("1. Sao lưu dữ liệu (Backup)"), footer: Text("Xuất toàn bộ \(manager.profiles.count) profiles, lịch sử độc lập và cấu hình proxy ra file JSON để lưu trữ hoặc chuyển thiết bị.")) {
                    Button(action: {
                        if let url = manager.exportBackup() {
                            exportFileURL = url
                            showingExportShareSheet = true
                        } else {
                            statusAlertMessage = "Không thể tạo file sao lưu."
                            showingStatusAlert = true
                        }
                    }) {
                        Label("Xuất File Sao Lưu (.json)", systemImage: "arrow.down.doc.fill")
                            .foregroundColor(.blue)
                    }
                }
                
                Section(header: Text("2. Phục hồi dữ liệu (Restore)"), footer: Text("Chọn file sao lưu .json đã lưu trước đó để phục hồi lại toàn bộ danh sách profiles và lịch sử.")) {
                    Button(action: {
                        showingFileImporter = true
                    }) {
                        Label("Nạp File Phục Hồi (.json)", systemImage: "arrow.up.doc.fill")
                            .foregroundColor(.green)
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
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let selectedURL = urls.first {
                        let ok = manager.restoreBackup(from: selectedURL)
                        statusAlertMessage = ok ? "Phục hồi thành công \(manager.profiles.count) profiles!" : "Lỗi khi đọc file sao lưu."
                        showingStatusAlert = true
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
    
    public var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Tên")) {
                    TextField("Tên", text: $profile.name)
                }
                Section(header: Text("Proxy")) {
                    TextField("host:port hoặc user:pass@host:port", text: $profile.proxy)
                }
                Section(header: Text("Trạng thái Facebook")) {
                    Toggle("Đã đăng nhập Facebook (Chấm xanh)", isOn: $profile.fbLoggedIn)
                }
            }
            .navigationTitle(profile.name)
            .navigationBarItems(
                leading: Button("Đóng") { dismiss() },
                trailing: Button("Lưu") {
                    manager.updateProfile(profile)
                    dismiss()
                }
                .font(.headline)
            )
        }
    }
}

// MARK: - Add Single Profile Sheet
public struct AddProfileSheet: View {
    @ObservedObject var manager: ProfileManager
    @Environment(\.dismiss) var dismiss
    
    @State private var name: String = ""
    @State private var group: String = "Muse AI"
    @State private var proxy: String = ""
    @State private var notes: String = ""
    
    public var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Thông tin Profile OCS")) {
                    TextField("Tên Profile (vd: Muse \(manager.profiles.count + 1))", text: $name)
                    TextField("Nhóm (Muse AI, Facebook, YouTube...)", text: $group)
                }
                
                Section(header: Text("Proxy riêng (Tùy chọn)")) {
                    TextField("host:port hoặc user:pass@host:port", text: $proxy)
                        .autocapitalization(.none)
                }
                
                Section(header: Text("Ghi chú")) {
                    TextField("Ghi chú nội bộ...", text: $notes)
                }
            }
            .navigationTitle("Tạo Profile Mới")
            .navigationBarItems(
                leading: Button("Hủy") { dismiss() },
                trailing: Button("Tạo") {
                    manager.addProfile(name: name, group: group, proxy: proxy, notes: notes)
                    dismiss()
                }
                .font(.headline)
            )
        }
    }
}

// MARK: - Batch Create Sheet
public struct BatchCreateSheet: View {
    @ObservedObject var manager: ProfileManager
    @Environment(\.dismiss) var dismiss
    
    @State private var prefix: String = "Muse"
    @State private var count: Int = 10
    @State private var group: String = "Muse AI"
    
    public var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Tạo nhanh nhiều profile OCS")) {
                    TextField("Tiền tố (vd: Muse)", text: $prefix)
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
            }
            .navigationTitle("Tạo nhanh nhiều Clone")
            .navigationBarItems(
                leading: Button("Hủy") { dismiss() },
                trailing: Button("Tạo \(count) Profile") {
                    manager.batchCreateProfiles(prefix: prefix, count: count, group: group)
                    dismiss()
                }
                .font(.headline)
            )
        }
    }
}

// MARK: - Global App Settings Sheet
public struct SettingsSheet: View {
    @ObservedObject var manager: ProfileManager
    @Environment(\.dismiss) var dismiss
    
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
                
                Section(header: Text("Thông tin ứng dụng")) {
                    HStack {
                        Text("Thương hiệu")
                        Spacer()
                        Text("OCS LONG AT")
                            .fontWeight(.bold)
                            .foregroundColor(.blue)
                    }
                    HStack {
                        Text("Phiên bản")
                        Spacer()
                        Text("2.0.0 (Local Data)")
                            .foregroundColor(.gray)
                    }
                    HStack {
                        Text("Động cơ WebView")
                        Spacer()
                        Text("Apple WKWebsiteDataStore (Isolated)")
                            .foregroundColor(.gray)
                    }
                }
            }
            .navigationTitle("Cài đặt OCS LONG AT")
            .navigationBarItems(trailing: Button("Xong") { dismiss() })
        }
    }
}
