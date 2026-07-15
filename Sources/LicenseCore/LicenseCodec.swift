import CryptoKit
import Foundation

public enum LicenseCodecError: LocalizedError, Equatable {
    case invalidFormat
    case unsupportedVersion
    case invalidSignature
    case legacyLicenseUnsupported

    public var errorDescription: String? {
        switch self {
        case .invalidFormat: return "授权码格式不正确。"
        case .unsupportedVersion: return "授权码版本不受支持。"
        case .invalidSignature: return "授权码签名无效。"
        case .legacyLicenseUnsupported: return "旧版授权码已停用，请重新获取机器绑定授权码。"
        }
    }
}

public enum LicenseCodec {
    public static func sign(_ payload: SignedLicensePayload, privateKey: P256.Signing.PrivateKey) throws -> String {
        let data = try encode(payload)
        let signature = try privateKey.signature(for: data)
        return "MOSR2.\(base64URL(data)).\(base64URL(signature.derRepresentation))"
    }

    public static func verify(_ key: String, publicKey: P256.Signing.PublicKey) throws -> SignedLicensePayload {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("MOSR-") {
            throw LicenseCodecError.legacyLicenseUnsupported
        }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[0] == "MOSR2",
              let payloadData = decodeBase64URL(parts[1]),
              let signatureData = decodeBase64URL(parts[2]),
              let signature = try? P256.Signing.ECDSASignature(derRepresentation: signatureData)
        else {
            throw LicenseCodecError.invalidFormat
        }
        guard publicKey.isValidSignature(signature, for: payloadData) else {
            throw LicenseCodecError.invalidSignature
        }
        let payload: SignedLicensePayload = try decode(payloadData)
        guard payload.version == 2 else {
            throw LicenseCodecError.unsupportedVersion
        }
        return payload
    }

    public static func encodeRequest(_ payload: LicenseRequestPayload) throws -> String {
        "MOSRREQ1.\(base64URL(try encode(payload)))"
    }

    public static func decodeRequest(_ request: String) throws -> LicenseRequestPayload {
        let parts = request.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ".", omittingEmptySubsequences: false)
            .map(String.init)
        guard parts.count == 2, parts[0] == "MOSRREQ1", let data = decodeBase64URL(parts[1]) else {
            throw LicenseCodecError.invalidFormat
        }
        let payload: LicenseRequestPayload = try decode(data)
        guard payload.version == 1 else {
            throw LicenseCodecError.unsupportedVersion
        }
        return payload
    }

    private static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    private static func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw LicenseCodecError.invalidFormat
        }
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func decodeBase64URL(_ value: String) -> Data? {
        var base64 = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }
}
