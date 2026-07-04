import Foundation

enum DeviceNotes {
    static let storageKey = "deviceNotes"
    static let maxLength = 32

    static func note(for device: GatewayDevice, in notes: [String: String]) -> String {
        if let key = storageKey(for: device), let note = notes[key] {
            return note
        }
        let ipKey = temporaryIPKey(for: device.ipAddress)
        return notes[ipKey] ?? ""
    }

    static func set(_ note: String, for device: GatewayDevice, in notes: inout [String: String]) {
        guard let key = storageKey(for: device) else {
            return
        }
        let normalized = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
        if normalized.isEmpty {
            notes.removeValue(forKey: key)
        } else {
            notes[key] = normalized
        }
    }

    static func migrateTemporaryIPNotes(for devices: [GatewayDevice], in notes: inout [String: String]) {
        for device in devices {
            guard let macKey = macKey(for: device.macAddress) else {
                continue
            }
            let ipKey = temporaryIPKey(for: device.ipAddress)
            guard let temporaryNote = notes[ipKey] else {
                continue
            }
            if notes[macKey] == nil {
                notes[macKey] = temporaryNote
            }
            notes.removeValue(forKey: ipKey)
        }
    }

    static func load(from defaults: UserDefaults = .standard) -> [String: String] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func save(_ notes: [String: String], to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(notes) else {
            return
        }
        defaults.set(data, forKey: storageKey)
    }

    private static func storageKey(for device: GatewayDevice) -> String? {
        macKey(for: device.macAddress) ?? temporaryIPKey(for: device.ipAddress)
    }

    private static func macKey(for macAddress: String?) -> String? {
        guard let macAddress else {
            return nil
        }
        let normalized = macAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty, normalized != "(incomplete)" else {
            return nil
        }
        return "mac:\(normalized)"
    }

    private static func temporaryIPKey(for ipAddress: String) -> String {
        "ip:\(ipAddress.trimmingCharacters(in: .whitespacesAndNewlines))"
    }
}
