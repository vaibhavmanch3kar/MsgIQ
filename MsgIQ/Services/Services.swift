import Foundation
import UIKit
import CryptoKit
import CommonCrypto
import LocalAuthentication
import UserNotifications
import CoreSpotlight
import MsgIQCore

// MARK: - Backup encryption

enum BackupError: LocalizedError {
    case wrongPassphraseOrDamaged
    case notABackup
    case weakPassphrase

    var errorDescription: String? {
        switch self {
        case .wrongPassphraseOrDamaged: return "That passphrase does not open this backup, or the file is damaged."
        case .notABackup: return "This file is not a MsgIQ backup."
        case .weakPassphrase: return "Use a passphrase of at least 8 characters."
        }
    }
}

/// Backups are compressed, then sealed with AES-256-GCM under a key stretched
/// from the user's passphrase (PBKDF2-HMAC-SHA256). Without the passphrase the
/// file cannot be read, wherever it is stored.
enum BackupCrypto {
    static let magic = Data("MSGIQBK1".utf8)
    static let rounds: UInt32 = 210_000

    static func key(passphrase: String, salt: Data, rounds: UInt32 = BackupCrypto.rounds) -> SymmetricKey? {
        var derived = [UInt8](repeating: 0, count: 32)
        let length = passphrase.utf8.count
        let status = salt.withUnsafeBytes { raw -> Int32 in
            guard let saltBase = raw.bindMemory(to: UInt8.self).baseAddress else { return -1 }
            return CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), passphrase, length, saltBase, salt.count,
                                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &derived, derived.count)
        }
        guard status == kCCSuccess else { return nil }
        return SymmetricKey(data: Data(derived))
    }

    static func seal(_ plain: Data, passphrase: String, rounds: UInt32 = BackupCrypto.rounds) throws -> Data {
        guard passphrase.count >= 8 else { throw BackupError.weakPassphrase }
        var salt = Data(count: 16)
        let ok = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        guard ok == errSecSuccess, let key = key(passphrase: passphrase, salt: salt, rounds: rounds) else { throw BackupError.wrongPassphraseOrDamaged }
        let packed = (try? (plain as NSData).compressed(using: .zlib) as Data) ?? plain
        let flag = Data([packed.count < plain.count ? 1 : 0])
        let body = packed.count < plain.count ? packed : plain
        let box = try AES.GCM.seal(body, using: key, authenticating: magic)
        guard let combined = box.combined else { throw BackupError.wrongPassphraseOrDamaged }
        var roundsLE = rounds.littleEndian
        let roundsData = Data(bytes: &roundsLE, count: 4)
        return magic + roundsData + flag + salt + combined
    }

    static func open(_ file: Data, passphrase: String) throws -> Data {
        let header = magic.count + 4 + 1 + 16
        guard file.count > header, file.prefix(magic.count) == magic else { throw BackupError.notABackup }
        let bytes = [UInt8](file.prefix(header))
        let rounds = UInt32(bytes[magic.count]) | UInt32(bytes[magic.count + 1]) << 8 | UInt32(bytes[magic.count + 2]) << 16 | UInt32(bytes[magic.count + 3]) << 24
        let compressed = bytes[magic.count + 4] == 1
        let salt = Data(bytes[(magic.count + 5)..<header])
        guard rounds >= 1000, rounds <= 5_000_000, let key = key(passphrase: passphrase, salt: salt, rounds: rounds) else {
            throw BackupError.wrongPassphraseOrDamaged
        }
        do {
            let box = try AES.GCM.SealedBox(combined: Data(file.dropFirst(header)))
            let body = try AES.GCM.open(box, using: key, authenticating: magic)
            if compressed { return try (body as NSData).decompressed(using: .zlib) as Data }
            return body
        } catch {
            throw BackupError.wrongPassphraseOrDamaged
        }
    }
}

// MARK: - Keychain

/// Holds the backup passphrase when the user asks MsgIQ to remember it.
/// Stored for this device only and readable only while the iPhone is unlocked.
enum Keychain {
    static let service = "com.nirvaish.msgiq.backup"

    static func set(_ value: String, account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(account: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account,
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func remove(account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
    }
}

// MARK: - Face ID

enum Biometrics {
    enum Outcome { case unlocked, failed, noDeviceLock }

    static var kindName: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch ctx.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return "your passcode"
        }
    }

    /// Asks for Face ID, falling back to the device passcode.
    static func unlock(reason: String) async -> Outcome {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return .noDeviceLock }
        do {
            return try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? .unlocked : .failed
        } catch {
            return .failed
        }
    }
}

// MARK: - Haptics

@MainActor
enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

// MARK: - Notifications

enum Notifier {
    static let reminderCategory = "MSGIQ_REMINDER"
    static let draftCategory = "MSGIQ_DRAFT"
    static let doneAction = "MSGIQ_DONE"
    static let snoozeAction = "MSGIQ_SNOOZE"
    static let reminderPrefix = "rem-"
    static let draftPrefix = "draft-"

    static func registerCategories() {
        let done = UNNotificationAction(identifier: doneAction, title: "Mark done", options: [])
        let snooze = UNNotificationAction(identifier: snoozeAction, title: "Remind me in 1 hour", options: [])
        let reminder = UNNotificationCategory(identifier: reminderCategory, actions: [done, snooze], intentIdentifiers: [], options: [])
        let draft = UNNotificationCategory(identifier: draftCategory, actions: [], intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([reminder, draft])
    }

    static func isAuthorized() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Replaces every pending reminder alert with the given list (iOS keeps at most 64 per app).
    static func reschedule(_ reminders: [(id: String, title: String, subtitle: String, due: Date, hasTime: Bool)], leadMinutes: Int, enabled: Bool, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(reminderPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard enabled, await isAuthorized() else { return }
        for r in reminders.prefix(40) {
            // A date without a time is announced at 9 in the morning of that day.
            var fire = r.hasTime ? r.due.addingTimeInterval(-Double(leadMinutes) * 60) : Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: r.due) ?? r.due
            if fire <= now { fire = r.due }
            guard fire > now.addingTimeInterval(30) else { continue }
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.subtitle
            content.sound = .default
            content.categoryIdentifier = reminderCategory
            content.userInfo = ["reminder": r.id]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let request = UNNotificationRequest(identifier: reminderPrefix + r.id, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
            try? await center.add(request)
        }
    }

    /// "Scheduled send" in Smart Assistant mode: iOS lets no app send an SMS by itself,
    /// so MsgIQ reminds the user and opens the message ready to send.
    static func scheduleDraft(id: String, recipients: String, at date: Date) async {
        let content = UNMutableNotificationContent()
        content.title = "Time to send your message"
        content.body = recipients.isEmpty ? "Open MsgIQ to send it." : "To \(recipients). Open MsgIQ to send it."
        content.sound = .default
        content.categoryIdentifier = draftCategory
        content.userInfo = ["draft": id]
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let request = UNNotificationRequest(identifier: draftPrefix + id, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        try? await UNUserNotificationCenter.current().add(request)
    }

    static func cancelDraft(id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [draftPrefix + id])
    }
}

// MARK: - Spotlight

/// Puts the user's own reminders (never message text) into iPhone search.
enum Spotlight {
    static let domain = "com.nirvaish.msgiq.reminders"

    static func index(_ reminders: [(id: String, title: String, subtitle: String, due: Date, hasTime: Bool)]) {
        let index = CSSearchableIndex.default()
        index.deleteSearchableItems(withDomainIdentifiers: [domain]) { _ in
            let items = reminders.map { r -> CSSearchableItem in
                let attributes = CSSearchableItemAttributeSet(contentType: .content)
                attributes.title = r.title
                attributes.contentDescription = r.subtitle
                attributes.dueDate = r.due
                let item = CSSearchableItem(uniqueIdentifier: r.id, domainIdentifier: domain, attributeSet: attributes)
                item.expirationDate = r.due.addingTimeInterval(7 * 86_400)
                return item
            }
            index.indexSearchableItems(items, completionHandler: nil)
        }
    }

    static func clear() {
        CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [domain], completionHandler: nil)
    }
}
