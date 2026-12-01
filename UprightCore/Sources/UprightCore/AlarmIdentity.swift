import Foundation

public enum AlarmIdentity {
    /// Stable namespace for alarm ids derived from an alarm and a morning.
    public static let namespace = UUID(uuidString: "8F3C2A10-6B4E-4D77-9C21-5A0E7B1D44C2")!

    public static func backup(
        alarmID: UUID,
        dayKey: String,
        hour: Int,
        minute: Int,
        index: Int
    ) -> UUID {
        uuidV5(name: "backup|\(alarmID.uuidString.lowercased())|\(dayKey)|\(hour):\(minute)|\(index)")
    }

    public static func wake(alarmID: UUID, dayKey: String) -> UUID {
        uuidV5(name: "wake|\(alarmID.uuidString.lowercased())|\(dayKey)")
    }

    public static func uuidV5(namespace: UUID = AlarmIdentity.namespace, name: String) -> UUID {
        var digest = SHA1.hash(namespace.octets + Array(name.utf8))
        digest[6] = (digest[6] & 0x0F) | 0x50
        digest[8] = (digest[8] & 0x3F) | 0x80
        return UUID(uuid: (
            digest[0], digest[1], digest[2], digest[3],
            digest[4], digest[5], digest[6], digest[7],
            digest[8], digest[9], digest[10], digest[11],
            digest[12], digest[13], digest[14], digest[15]
        ))
    }
}

extension UUID {
    var octets: [UInt8] {
        [
            uuid.0, uuid.1, uuid.2, uuid.3,
            uuid.4, uuid.5, uuid.6, uuid.7,
            uuid.8, uuid.9, uuid.10, uuid.11,
            uuid.12, uuid.13, uuid.14, uuid.15
        ]
    }
}
