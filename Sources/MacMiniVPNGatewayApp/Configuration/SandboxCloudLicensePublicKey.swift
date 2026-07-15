import CryptoKit
import Foundation

enum SandboxCloudLicensePublicKey {
    // Task 10 must replace this Task 5 interoperability-fixture public key with
    // the dedicated sandbox cloud signing public key. Never add its private key here.
    private static let x963Base64 = "BHmJU+foE0/fPBOfY9P7zMJSootspQWeYYN0qBIxJA8/yDJnrscl4YtmF2w2hdElcgGmcDOBlYWiKiljUBWa5ws="

    static let publicKey = try! P256.Signing.PublicKey(
        x963Representation: Data(base64Encoded: x963Base64)!
    )
}
