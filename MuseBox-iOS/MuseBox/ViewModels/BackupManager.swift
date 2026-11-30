import Foundation

public struct BackupPayload: Codable {
    public let appName: String
    public let version: String
    public let exportDate: Date
    public let totalProfiles: Int
    public let profiles: [Profile]
    
    public init(profiles: [Profile]) {
        self.appName = "OCS Browser"
        self.version = "3.0.0"
        self.exportDate = Date()
        self.totalProfiles = profiles.count
        self.profiles = profiles
    }
}

public class BackupManager {
    public static let shared = BackupManager()
    
    private init() {}
    
    /// Exports all profiles with independent history and settings to a JSON file in Documents
    public func exportBackup(profiles: [Profile]) -> URL? {
        let payload = BackupPayload(profiles: profiles)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(payload)
            
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd"
            let dateStr = dateFormatter.string(from: Date())
            
            let fileName = "OCS_LONG_AT_Backup_\(dateStr).json"
            let tempDir = FileManager.default.temporaryDirectory
            let fileURL = tempDir.appendingPathComponent(fileName)
            
            try data.write(to: fileURL)
            return fileURL
        } catch {
            print("Failed to export backup: \(error)")
            return nil
        }
    }
    
    /// Restores profiles from a selected JSON backup file
    public func restoreBackup(from fileURL: URL) throws -> [Profile] {
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        
        let payload = try decoder.decode(BackupPayload.self, from: data)
        return payload.profiles
    }
}
