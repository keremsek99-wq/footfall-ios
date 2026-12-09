import Foundation
import Security
import UprightCore

/// Where the app leaves the `AlarmBoard` for the widget extension.
///
/// A keychain item in the shared group `<team>.com.keremsekerci.footfall.shared`, set in both
/// entitlements files as the first keychain group, so it is the default group for new items.
/// A keychain group under the team prefix is covered by every provisioning profile
/// (`<team>.*`) and needs no App ID setting. An App Group would, and automatic signing with
/// an App Store Connect API key does not register App Groups reliably in CI.
/// The board holds alarm times only; nothing in it is secret.
enum SharedBoard {
    static let widgetKind = "FootfallNextAlarm"

    private static let service = "com.keremsekerci.footfall.board"
    private static let account = "next-alarm"

    private static var match: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    /// True when the board was stored. Fails in the simulator without signing; the app carries on.
    @discardableResult
    static func write(_ board: AlarmBoard) -> Bool {
        guard let data = try? JSONEncoder().encode(board) else { return false }
        // Readable by the widget on the Lock Screen, from the first unlock after a restart.
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(match as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let add = match.merging(attributes) { $1 }
            return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    /// Nil before the app has written one, or before the first unlock after a restart.
    static func read() -> AlarmBoard? {
        var query = match
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(AlarmBoard.self, from: data)
    }
}
