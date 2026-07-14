import Foundation

enum BuildConfiguration {
    static let allowsBillingOverride: Bool = {
        #if INTERNAL_BUILD
        true
        #else
        false
        #endif
    }()
}
