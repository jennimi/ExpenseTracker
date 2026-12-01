//
//  ServiceAccountAuth.swift
//  Kira
//
//  Signs in as a Google service account (no login screen). The key file is
//  Kira/service-account.json, downloaded from Google Cloud Console and git-ignored.
//  Access tokens are kept in memory and refreshed automatically.
//

import Foundation

struct ServiceAccountCredentials: Decodable {
    let client_email: String
    let private_key: String

    static func load() -> ServiceAccountCredentials? {
        guard let url = Bundle.main.url(forResource: "service-account", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ServiceAccountCredentials.self, from: data)
    }
}

final class ServiceAccountAuth {
    static let shared = ServiceAccountAuth()

    private static let scope = "https://www.googleapis.com/auth/spreadsheets"
    private static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!
    private static let expiryLeeway: TimeInterval = 60

    private var cachedToken: String?
    private var cachedExpiry: Date = .distantPast
    private var inFlight: Task<String, Error>?

    private init() {}

    func accessToken() async throws -> String {
        if let token = cachedToken, cachedExpiry > Date().addingTimeInterval(Self.expiryLeeway) {
            return token
        }

        // Parallel requests share one token fetch.
        if let inFlight { return try await inFlight.value }

        let task = Task { try await self.fetchToken() }
        inFlight = task
        defer { inFlight = nil }
        return try await task.value
    }

    /// Call after a 401 so the next `accessToken()` fetches a fresh token.
    func invalidateAccessToken() {
        cachedToken = nil
        cachedExpiry = .distantPast
    }

    // MARK: - Token exchange

    private struct TokenResponse: Decodable {
        let access_token: String
        let expires_in: Int
    }

    private struct TokenError: Decodable {
        let error: String
        let error_description: String?
    }

    private func fetchToken() async throws -> String {
        guard let credentials = ServiceAccountCredentials.load() else { throw SheetsError.notConfigured }

        let assertion: String
        do {
            assertion = try JWTSigner.makeJWT(
                issuer: credentials.client_email,
                scope: Self.scope,
                audience: Self.tokenURL.absoluteString,
                privateKeyPEM: credentials.private_key
            )
        } catch {
            throw SheetsError.auth("The private key in service-account.json could not be read.")
        }

        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "grant_type", value: "urn:ietf:params:oauth:grant-type:jwt-bearer"),
            URLQueryItem(name: "assertion", value: assertion)
        ]

        var request = URLRequest(url: Self.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.percentEncodedQuery?.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0

        guard (200..<300).contains(status) else {
            let failure = try? JSONDecoder().decode(TokenError.self, from: data)
            throw SheetsError.auth(failure?.error_description ?? failure?.error ?? "Google token request failed (\(status))")
        }

        let token = try JSONDecoder().decode(TokenResponse.self, from: data)
        cachedToken = token.access_token
        cachedExpiry = Date().addingTimeInterval(TimeInterval(token.expires_in))
        return token.access_token
    }
}
