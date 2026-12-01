//
//  JWTSigner.swift
//  Kira
//
//  Builds the RS256-signed JWT that a Google service account exchanges for an access token.
//  Uses the Security framework only; no third-party packages.
//

import Foundation
import Security

enum JWTSigner {
    enum SignerError: Error {
        case invalidKey
        case signingFailed
    }

    static func makeJWT(
        issuer: String,
        scope: String,
        audience: String,
        privateKeyPEM: String,
        now: Date = Date()
    ) throws -> String {
        let issuedAt = Int(now.timeIntervalSince1970)
        let header: [String: Any] = ["alg": "RS256", "typ": "JWT"]
        let claims: [String: Any] = [
            "iss": issuer,
            "scope": scope,
            "aud": audience,
            "iat": issuedAt,
            "exp": issuedAt + 3600
        ]

        let encodedHeader = base64URL(try JSONSerialization.data(withJSONObject: header, options: [.sortedKeys]))
        let encodedClaims = base64URL(try JSONSerialization.data(withJSONObject: claims, options: [.sortedKeys]))
        let signingInput = "\(encodedHeader).\(encodedClaims)"

        let signature = try sign(Data(signingInput.utf8), privateKeyPEM: privateKeyPEM)
        return "\(signingInput).\(base64URL(signature))"
    }

    static func sign(_ message: Data, privateKeyPEM: String) throws -> Data {
        let key = try privateKey(fromPEM: privateKeyPEM)
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(
            key, .rsaSignatureMessagePKCS1v15SHA256, message as CFData, &error
        ) as Data? else {
            throw SignerError.signingFailed
        }
        return signature
    }

    // MARK: - Key loading

    private static func privateKey(fromPEM pem: String) throws -> SecKey {
        let isPKCS8 = pem.contains("BEGIN PRIVATE KEY")
        let base64 = pem
            .components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("-----") }
            .joined()

        guard let der = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else {
            throw SignerError.invalidKey
        }

        // SecKey wants a PKCS#1 RSAPrivateKey. Google's JSON keys are PKCS#8, which wraps it.
        let pkcs1 = isPKCS8 ? try unwrapPKCS8(der) : der

        let attributes: [CFString: Any] = [
            kSecAttrKeyType: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass: kSecAttrKeyClassPrivate
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(pkcs1 as CFData, attributes as CFDictionary, &error) else {
            throw SignerError.invalidKey
        }
        return key
    }

    /// PrivateKeyInfo ::= SEQUENCE { version INTEGER, algorithm SEQUENCE, privateKey OCTET STRING }
    private static func unwrapPKCS8(_ der: Data) throws -> Data {
        var outer = DERReader(bytes: [UInt8](der))
        var info = DERReader(bytes: try outer.read(tag: 0x30))
        _ = try info.read(tag: 0x02)
        _ = try info.read(tag: 0x30)
        return Data(try info.read(tag: 0x04))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Just enough ASN.1 DER to walk a PKCS#8 wrapper.
private struct DERReader {
    let bytes: [UInt8]
    var position = 0

    init(bytes: [UInt8]) { self.bytes = bytes }

    mutating func read(tag: UInt8) throws -> [UInt8] {
        guard position < bytes.count, bytes[position] == tag else { throw JWTSigner.SignerError.invalidKey }
        position += 1

        guard position < bytes.count else { throw JWTSigner.SignerError.invalidKey }
        let first = bytes[position]
        position += 1

        var length = Int(first)
        if first >= 0x80 {
            let byteCount = Int(first & 0x7F)
            guard (1...4).contains(byteCount), position + byteCount <= bytes.count else {
                throw JWTSigner.SignerError.invalidKey
            }
            length = 0
            for _ in 0..<byteCount {
                length = (length << 8) | Int(bytes[position])
                position += 1
            }
        }

        guard position + length <= bytes.count else { throw JWTSigner.SignerError.invalidKey }
        defer { position += length }
        return Array(bytes[position..<position + length])
    }
}
