import CryptoKit
import Foundation

#if TEST_PAYMENT
enum TestLicensePublicKey {
    private static let x963Base64 = "BAEc/5DyPHDY3evq1KLelA9jjpd/serqHjZWPWpvxvL4ZbDxDqXGs5D5PdNYo84RhmRjexhQINgbsykRLjB+Q3E="

    static let publicKey = try! P256.Signing.PublicKey(
        x963Representation: Data(base64Encoded: x963Base64)!
    )
}
#endif
