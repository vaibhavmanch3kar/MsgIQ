import Foundation
import IdentityLookup
import MsgIQCore

/// The SMS filter iOS calls for texts from senders who are not in the user's
/// contacts. It sorts one message at a time, entirely on the device.
///
/// What it deliberately does not do:
/// - it writes nothing: no file, no preferences, no shared space, no log of the text;
/// - it never defers to a server (there is no network URL in its Info.plist);
/// - it passes nothing to the MsgIQ app. It only reads the user's rules,
///   re-filed senders and blocked senders that the app placed in the shared space.
final class MessageFilterExtension: ILMessageFilterExtension {}

extension MessageFilterExtension: ILMessageFilterQueryHandling, ILMessageFilterCapabilitiesQueryHandling {
    func handle(_ capabilitiesQueryRequest: ILMessageFilterCapabilitiesQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterCapabilitiesQueryResponse) -> Void) {
        let response = ILMessageFilterCapabilitiesQueryResponse()
        // iOS accepts at most five sub-folders of each kind.
        response.transactionalSubActions = [.transactionalFinance, .transactionalOrders, .transactionalReminders,
                                            .transactionalHealth, .transactionalPublicServices]
        response.promotionalSubActions = [.promotionalOffers, .promotionalCoupons, .promotionalOthers]
        completion(response)
    }

    func handle(_ queryRequest: ILMessageFilterQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterQueryResponse) -> Void) {
        let response = ILMessageFilterQueryResponse()
        guard let body = queryRequest.messageBody, !body.isEmpty else {
            response.action = .none
            completion(response)
            return
        }
        let verdict = FilterDecision.verdict(sender: queryRequest.sender ?? "", body: body, settings: FilterSettings.load())
        let mapped = FilterDecision.map(verdict)
        response.action = mapped.action
        response.subAction = mapped.subAction
        completion(response)
    }
}

/// The user's choices, as mirrored by the app. Read-only here.
struct FilterSettings {
    var rules: [UserRule] = []
    var learned: [String: MessageCategory] = [:]
    var blocked: Set<String> = []

    static func load() -> FilterSettings {
        let shared = AppGroup.defaults
        var s = FilterSettings()
        let decoder = JSONDecoder()
        if let d = shared.data(forKey: SharedKeys.filterRules), let v = try? decoder.decode([UserRule].self, from: d) { s.rules = v }
        if let d = shared.data(forKey: SharedKeys.filterLearned), let v = try? decoder.decode([String: MessageCategory].self, from: d) { s.learned = v }
        if let d = shared.data(forKey: SharedKeys.filterBlocked), let v = try? decoder.decode([String].self, from: d) { s.blocked = Set(v) }
        return s
    }
}

enum FilterDecision {
    static func verdict(sender: String, body: String, settings: FilterSettings) -> FilterVerdict {
        if settings.blocked.contains(SenderAnalyzer.analyze(sender).key) { return .junk }
        let context = AnalysisContext(rules: settings.rules, learnedSenders: settings.learned, timeZone: .current)
        let analysis = MessageAnalyzer(context: context)
            .analyze(IncomingMessage(sender: sender, body: body, date: Date(), direction: .incoming))
        return FilterVerdict.from(analysis)
    }

    static func map(_ verdict: FilterVerdict) -> (action: ILMessageFilterAction, subAction: ILMessageFilterSubAction) {
        switch verdict {
        case .allow: return (.allow, .none)
        case .junk: return (.junk, .none)
        case .promotionOffers: return (.promotion, .promotionalOffers)
        case .promotionCoupons: return (.promotion, .promotionalCoupons)
        case .promotionOthers: return (.promotion, .promotionalOthers)
        case .transactionFinance: return (.transaction, .transactionalFinance)
        case .transactionOrders: return (.transaction, .transactionalOrders)
        case .transactionReminders: return (.transaction, .transactionalReminders)
        case .transactionHealth: return (.transaction, .transactionalHealth)
        case .transactionPublicServices: return (.transaction, .transactionalPublicServices)
        // Not among the five declared sub-folders: these land in Transactions itself.
        case .transactionCarrier, .transactionRewards, .transactionOthers: return (.transaction, .none)
        }
    }
}
