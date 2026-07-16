import CryptoKit
import Foundation

enum SandboxCloudLicensePublicKey {
    // Dedicated sandbox cloud signing public key. The private key is never bundled.
    private static let x963Base64 = "BFtQ0OGgg6mm/YV5cqpiJsdEcRwiX1+fMveNC6SoBTZxJMek3EzH1aPUqExsNRByW2tZUokT5FYdCvvDWC9jBOw="

    static let publicKey = try! P256.Signing.PublicKey(
        x963Representation: Data(base64Encoded: x963Base64)!
    )
}
