//
//  ApiKeyManager.swift
//  RafeWomen
//
//  Secure storage for API keys using Keychain Services
//

import Foundation
import Security
import CryptoKit

/// Manages secure storage of API keys in Keychain
class ApiKeyManager {
    
    // MARK: - Singleton
    
    static let shared = ApiKeyManager()
    
    private init() {
        // Initialize keys from encrypted file on first launch
        UserDefaults.standard.removeObject(forKey: initializationKey)
        initializeKeysFromEncryptedFile()
    }
    
    // MARK: - Properties
    
    // Use the app's bundle identifier as the service name
    private var service: String {
        return Bundle.main.bundleIdentifier ?? "com.projectname.apiKeys"
    }
    
    // UserDefaults key to track initialization
    private let initializationKey = "ApiKeyManager_Initialized"
    
    // Get project name from bundle (should match what Swifty used for encryption)
    private var projectName: String {
        // Try to get from bundle identifier or use a default
        if let bundleId = Bundle.main.bundleIdentifier {
            // Extract project name from bundle ID (e.g., "com.example.MyApp" -> "MyApp")
            let components = bundleId.components(separatedBy: ".")
            return components.last ?? "RafeWomen"
        }
        return "RafeWomen"
    }
    
    // Values in ENCRYPTED_KEYS.plist are encrypted with a key derived from
    // "RafeWomen". The bundle id's last component ("rafe") is tried first,
    // then this name, so existing entries still decrypt.
    private static let legacyProjectName = "RafeWomen"

    // MARK: - Public Methods
    
    /// Retrieve an API key from Keychain
    /// - Parameter key: The key name (e.g., "OPENAI_API_KEY")
    /// - Returns: The API key value, or nil if not found
    func get(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        if status == errSecSuccess,
           let data = result as? Data,
           let string = String(data: data, encoding: .utf8) {
            return string
        }
        
        return nil
    }
    
    /// Check if an API key exists in Keychain
    /// - Parameter key: The key name
    /// - Returns: True if the key exists, false otherwise
    func has(key: String) -> Bool {
        return get(key: key) != nil
    }
    
    // MARK: - Private Methods
    
    /// Initializes API keys from encrypted file on first launch
    private func initializeKeysFromEncryptedFile() {
        // Check if already initialized
        if UserDefaults.standard.bool(forKey: initializationKey) {
            return
        }

        // Read encrypted plist from bundle
        guard let bundlePath = Bundle.main.path(forResource: "ENCRYPTED_KEYS", ofType: "plist") else {
            UserDefaults.standard.set(true, forKey: initializationKey)
            return
        }

        guard let plistData = try? Data(contentsOf: URL(fileURLWithPath: bundlePath)) else {
            UserDefaults.standard.set(true, forKey: initializationKey)
            return
        }

        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] else {
            UserDefaults.standard.set(true, forKey: initializationKey)
            return
        }

        // Decrypt each value and store in Keychain
        for (key, encryptedValue) in plist {
            
            guard let encryptedString = encryptedValue as? String else {
                continue
            }

            let decryptedValue: String?
            if let decrypted = decryptValue(encryptedString, projectName: projectName)
                ?? decryptValue(encryptedString, projectName: Self.legacyProjectName) {
                decryptedValue = decrypted
            } else if Self.looksLikePlaintextKey(encryptedString) {
                // Keys pasted directly into ENCRYPTED_KEYS.plist (not
                // encrypted) are accepted as-is so the app still boots
                // with a working key.
                decryptedValue = encryptedString.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                decryptedValue = nil
            }

            guard let decryptedValue else { continue }

            _ = save(key: key, value: decryptedValue)
        }

        // Mark as initialized
        UserDefaults.standard.set(true, forKey: initializationKey)
    }
    
    /// Save an API key to Keychain
    /// - Parameters:
    ///   - key: The key name
    ///   - value: The API key value
    /// - Returns: True if successful, false otherwise
    private func save(key: String, value: String) -> Bool {
        guard let data = value.data(using: .utf8) else {
            return false
        }
        
        // Delete existing item first (if any)
        _ = delete(key: key)
        
        // Create query for saving
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]
        
        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }
    
    /// Delete an API key from Keychain
    /// - Parameter key: The key name
    /// - Returns: True if successful, false otherwise
    private func delete(key: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
    
    /// Decrypts an encrypted API key value
    /// - Parameters:
    ///   - encryptedValue: Base64-encoded encrypted string
    ///   - projectName: Project name used to derive decryption key
    /// - Returns: Decrypted API key value, or nil if decryption fails
    private func decryptValue(_ encryptedValue: String, projectName: String) -> String? {
        // Decode from base64
        guard let encryptedData = Data(base64Encoded: encryptedValue) else {
            return nil
        }

        // Derive decryption key from project name
        let decryptionKey = deriveKey(from: projectName)
        
        // Create sealed box from combined data (nonce + ciphertext + tag)
        guard let sealedBox = try? AES.GCM.SealedBox(combined: encryptedData) else {
            return nil
        }
        
        // Decrypt
        do {
            let decryptedData = try AES.GCM.open(sealedBox, using: decryptionKey)
            let decryptedString = String(data: decryptedData, encoding: .utf8)
            return decryptedString
        } catch {
            return nil
        }
    }
    
    /// Heuristic for values pasted in plaintext instead of encrypted:
    /// a single token of reasonable length with no whitespace.
    private static func looksLikePlaintextKey(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= 20 && !trimmed.contains(where: { $0.isWhitespace })
    }

    /// Derives a symmetric key from project name using SHA256
    /// - Parameter projectName: Project name
    /// - Returns: Symmetric key for encryption/decryption
    private func deriveKey(from projectName: String) -> SymmetricKey {
        // Use SHA256 hash of project name as key material
        let keyData = SHA256.hash(data: projectName.data(using: .utf8) ?? Data())
        return SymmetricKey(data: keyData)
    }
}
