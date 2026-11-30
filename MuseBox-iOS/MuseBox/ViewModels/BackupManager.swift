import Foundation
import CryptoKit

// MARK: - Cookie backup model (v3.1)
//
// A profile's login sessions live in its WKWebsiteDataStore cookies.
// WKHTTPCookieStore CAN read real cookie values (getAllCookies) and can
// write them back (setCookie), so backups include cookies and a restore
// keeps most logins. What can NOT be exported through any public API is
// a page's localStorage / IndexedDB — services that keep their session
// there (Zalo Web, possibly Muse) may still ask for a fresh login
// after a restore. That is an iOS platform limit, not a backup bug.
//
// isHTTPOnly is intentionally not stored: HTTPCookie(properties:) has no
// way to set it when writing a cookie back, so the flag cannot round-trip.

public struct CookieBackup: Codable {
    public var name: String
    public var value: String
    public var domain: String
    public var path: String
    public var expiresDate: Date? // nil = session cookie
    public var isSecure: Bool

    public init(cookie: HTTPCookie) {
        self.name = cookie.name
        self.value = cookie.value
        self.domain = cookie.domain
        self.path = cookie.path
        self.expiresDate = cookie.expiresDate
        self.isSecure = cookie.isSecure
    }

    public func makeHTTPCookie() -> HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: path
        ]
        if isSecure { properties[.secure] = "TRUE" }
        if let expiresDate = expiresDate { properties[.expires] = expiresDate }
        return HTTPCookie(properties: properties)
    }
}

// MARK: - Backup payload

public struct BackupPayload: Codable {
    public let appName: String
    public let version: String
    public let exportDate: Date
    public let totalProfiles: Int
    public let profiles: [Profile]
    /// v3.1: cookies grouped by profile id (UUID string). Optional so
    /// backup files written by older versions still decode.
    public let cookies: [String: [CookieBackup]]?

    public init(profiles: [Profile], cookies: [String: [CookieBackup]]? = nil) {
        self.appName = "OCS Browser"
        self.version = "3.1.0"
        self.exportDate = Date()
        self.totalProfiles = profiles.count
        self.profiles = profiles
        self.cookies = cookies
    }
}

// MARK: - Encrypted backup envelope (v3.1)
//
// A backup file contains LIVE session cookies — whoever holds the file
// holds the logins. The optional password protection encrypts the whole
// payload JSON with AES-GCM; the key is derived from the password with
// PBKDF2-HMAC-SHA256 (implemented manually on CryptoKit's HMAC below).
// Envelope JSON: { "v": 1, "salt": b64(16 bytes), "nonce": b64(12 bytes),
//                  "data": b64(ciphertext || 16-byte GCM tag) }
// Encrypted files use the .ocsbackup extension.

public struct EncryptedBackupEnvelope: Codable {
    public var v: Int
    public var salt: String
    public var nonce: String
    public var data: String
}

public enum BackupFileError: Error {
    case needsPassword
    case wrongPassword
    case invalidFile
}

public enum BackupCrypto {
    public static let pbkdf2Iterations = 100_000
    public static let saltLength = 16

    /// PBKDF2-HMAC-SHA256, implemented directly on CryptoKit's HMAC so no
    /// extra framework import is needed. Derived key length: 32 bytes
    /// (one SHA-256 block, so a single PBKDF2 block is enough).
    public static func deriveKeyData(password: String, salt: Data) -> Data {
        let key = SymmetricKey(data: Data(password.utf8))
        func hmac(_ message: Data) -> Data {
            let mac = HMAC<SHA256>.authenticationCode(for: message, using: key)
            return mac.withUnsafeBytes { Data($0) }
        }
        var block = salt
        block.append(contentsOf: [0, 0, 0, 1]) // block index 1, big-endian
        var u = hmac(block)
        var t = u
        if pbkdf2Iterations > 1 {
            for _ in 2...pbkdf2Iterations {
                u = hmac(u)
                for i in 0..<t.count {
                    t[i] = t[i] ^ u[i]
                }
            }
        }
        return t
    }

    public static func encrypt(data: Data, password: String) throws -> Data {
        var rng = SystemRandomNumberGenerator()
        let salt = Data((0..<saltLength).map { _ in UInt8.random(in: UInt8.min...UInt8.max, using: &rng) })
        let key = SymmetricKey(data: deriveKeyData(password: password, salt: salt))
        let nonce = AES.GCM.Nonce()
        let sealed = try AES.GCM.seal(data, using: key, nonce: nonce)
        var combined = Data(sealed.ciphertext)
        combined.append(Data(sealed.tag))
        let envelope = EncryptedBackupEnvelope(
            v: 1,
            salt: salt.base64EncodedString(),
            nonce: Data(nonce).base64EncodedString(),
            data: combined.base64EncodedString()
        )
        return try JSONEncoder().encode(envelope)
    }

    public static func decrypt(data: Data, password: String) throws -> Data {
        let envelope = try JSONDecoder().decode(EncryptedBackupEnvelope.self, from: data)
        guard envelope.v == 1,
              let salt = Data(base64Encoded: envelope.salt),
              let nonceData = Data(base64Encoded: envelope.nonce),
              let combined = Data(base64Encoded: envelope.data),
              combined.count > 16 else {
            throw BackupFileError.wrongPassword
        }
        let key = SymmetricKey(data: deriveKeyData(password: password, salt: salt))
        let nonce = try AES.GCM.Nonce(data: nonceData)
        let ciphertext = combined.dropLast(16)
        let tag = combined.suffix(16)
        let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
        // Throws when the key is wrong (GCM authentication failure).
        return try AES.GCM.open(box, using: key)
    }
}

// MARK: - Backup manager

public class BackupManager {
    public static let shared = BackupManager()

    private init() {}

    public static func isEncryptedBackup(_ data: Data) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else { return false }
        return dict["salt"] != nil && dict["nonce"] != nil && dict["data"] != nil && dict["v"] != nil
    }

    public func encodePayload(_ payload: BackupPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    public func decodePayload(_ data: Data) throws -> BackupPayload {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(BackupPayload.self, from: data)
        } catch {
            throw BackupFileError.invalidFile
        }
    }

    /// Loads a backup payload from raw file data, decrypting first when
    /// the file is an encrypted envelope.
    public func loadPayload(from data: Data, password: String?) throws -> BackupPayload {
        if BackupManager.isEncryptedBackup(data) {
            guard let password = password, !password.isEmpty else {
                throw BackupFileError.needsPassword
            }
            let plain: Data
            do {
                plain = try BackupCrypto.decrypt(data: data, password: password)
            } catch {
                throw BackupFileError.wrongPassword
            }
            return try decodePayload(plain)
        }
        return try decodePayload(data)
    }

    /// Writes a payload to a file: plain JSON (.json) or, when a password
    /// is given, an AES-GCM encrypted envelope (.ocsbackup).
    /// Defaults to the temporary directory (for the share sheet); pass a
    /// folder to write somewhere permanent (per-profile folder export).
    public func writeBackup(payload: BackupPayload, password: String?, fileName: String? = nil, folder: URL? = nil) -> URL? {
        do {
            let json = try encodePayload(payload)
            let finalData: Data
            let ext: String
            if let password = password, !password.isEmpty {
                finalData = try BackupCrypto.encrypt(data: json, password: password)
                ext = "ocsbackup"
            } else {
                finalData = json
                ext = "json"
            }
            let directory = folder ?? FileManager.default.temporaryDirectory
            let name = fileName ?? "OCS_Browser_Backup_\(BackupManager.dateStamp())"
            let fileURL = directory.appendingPathComponent("\(name).\(ext)")
            try finalData.write(to: fileURL)
            return fileURL
        } catch {
            print("Failed to write backup: \(error)")
            return nil
        }
    }

    public static func dateStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }

    /// Makes a string safe to use as a file name: letters, digits, spaces,
    /// "-" and "_" survive; everything else becomes "-".
    public static func sanitizedFileName(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let result = String(cleaned).trimmingCharacters(in: .whitespaces)
        return result.isEmpty ? "Profile" : result
    }
}
