//
//  KeychainService.swift
//  Scroll and Cook
//
//  Speichert sensible Werte (z. B. API-Key) sicher im iOS-Keychain.
//

import Foundation
import Security

enum KeychainError: Error, LocalizedError {
    case unexpectedStatus(OSStatus)
    case dataConversionFailed

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            return AppLocalization.format("error.keychain.status %lld", status)
        case .dataConversionFailed:
            return AppLocalization.string("error.keychain.convert")
        }
    }
}

final class KeychainService: @unchecked Sendable {
    static let shared = KeychainService()

    private let service = "com.sparetimeprojects.scrollandcook"
    private let apiKeyAccount = "openai.api.key"
    private let apifyTokenAccount = "apify.api.token"

    private init() {}

    // MARK: - API-Key

    func saveAPIKey(_ key: String) throws {
        try save(value: key, account: apiKeyAccount)
    }

    func loadAPIKey() throws -> String? {
        try load(account: apiKeyAccount)
    }

    func deleteAPIKey() throws {
        try delete(account: apiKeyAccount)
    }

    // MARK: - Apify Token

    func saveApifyToken(_ token: String) throws {
        try save(value: token, account: apifyTokenAccount)
    }

    func loadApifyToken() throws -> String? {
        try load(account: apifyTokenAccount)
    }

    func deleteApifyToken() throws {
        try delete(account: apifyTokenAccount)
    }

    // MARK: - Generische Helpers

    private func save(value: String, account: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.dataConversionFailed
        }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)

        switch status {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var addQuery = baseQuery
            addQuery.merge(attributes) { _, new in new }
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.unexpectedStatus(addStatus)
            }
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func load(account: String) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        switch status {
        case errSecSuccess:
            guard let data = item as? Data,
                  let value = String(data: data, encoding: .utf8) else {
                throw KeychainError.dataConversionFailed
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func delete(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}
