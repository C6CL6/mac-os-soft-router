import Foundation

enum PaymentServiceConfigurationError: LocalizedError {
    case missingBaseURL
    case invalidBaseURL

    var errorDescription: String? {
        switch self {
        case .missingBaseURL:
            return "支付宝沙箱支付服务配置缺失，请联系管理员重新生成应用。"
        case .invalidBaseURL:
            return "支付宝沙箱支付服务配置无效，服务地址必须使用 HTTPS。"
        }
    }
}

struct PaymentServiceConfiguration {
    let baseURL: URL

    init(bundle: Bundle = .main) throws {
        guard let rawValue = bundle.object(forInfoDictionaryKey: "VPNPaymentServiceBaseURL") as? String,
              !rawValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw PaymentServiceConfigurationError.missingBaseURL
        }

        guard let url = URL(string: rawValue),
              url.scheme?.lowercased() == "https",
              url.host != nil
        else {
            throw PaymentServiceConfigurationError.invalidBaseURL
        }

        baseURL = url
    }
}
