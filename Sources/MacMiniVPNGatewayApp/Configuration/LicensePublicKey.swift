import CryptoKit
import Foundation

enum LicensePublicKey {
    #if TEST_PAYMENT
    static let publicKey = TestLicensePublicKey.publicKey
    #else
    private static let x963Base64 = "BHayA/zkxum3lfCpTSNEHbhKZpacCPG5+OLwg49cMOQUffZBJOqZydO90eoOEECRDWWkuGRX44GjbvzyTDuVc24="

    static let publicKey = try! P256.Signing.PublicKey(
        x963Representation: Data(base64Encoded: x963Base64)!
    )
    #endif
}
