import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// A Lock Screen countdown the user starts by hand from one of their reminders.
/// The time comes from the reminder itself; MsgIQ fetches nothing live.
struct ReminderActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var due: Date
        var note: String
    }
    var title: String
    var symbol: String
}
#endif
