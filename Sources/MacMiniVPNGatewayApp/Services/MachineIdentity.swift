import CryptoKit
import Foundation
import IOKit

enum MachineIdentity {
    static func currentCode() -> String {
        code(fromPlatformUUID: platformUUID() ?? ProcessInfo.processInfo.hostName)
    }

    static func code(fromPlatformUUID value: String) -> String {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let digest = SHA256.hash(data: Data(normalized.utf8))
        let compact = digest.map { String(format: "%02X", $0) }.joined().prefix(24)
        let groups = stride(from: 0, to: compact.count, by: 4).map { offset -> String in
            let start = compact.index(compact.startIndex, offsetBy: offset)
            let end = compact.index(start, offsetBy: min(4, compact.distance(from: start, to: compact.endIndex)))
            return String(compact[start..<end])
        }
        return "MOSR-MAC-" + groups.joined(separator: "-")
    }

    private static func platformUUID() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return IORegistryEntryCreateCFProperty(
            service,
            "IOPlatformUUID" as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() as? String
    }
}
