import Foundation

/// Which exact Pi-hole writes are honest for one name, given the last domain read.
/// POST can add a missing exact rule. Remove, disable, and re-enable use the item path.
public struct DomainRuleOffer: Sendable, Equatable {
    public var name: String
    public var canBlock: Bool
    public var canAllow: Bool
    public var note: String?

    public init(name: String, canBlock: Bool, canAllow: Bool, note: String?) {
        self.name = name
        self.canBlock = canBlock
        self.canAllow = canAllow
        self.note = note
    }

    /// Nil when the text is not a domain this phone will send.
    public static func decide(named raw: String, rules: [DNSDomainRule]) -> DomainRuleOffer? {
        guard let name = DomainName.normalized(raw) else { return nil }
        let matches = rules.filter { $0.exact && DomainName.normalized($0.name) == name }
        let allowOn = matches.contains { !$0.denied && $0.enabled }
        let allowOff = matches.contains { !$0.denied && !$0.enabled }
        let denyOn = matches.contains { $0.denied && $0.enabled }
        let denyOff = matches.contains { $0.denied && !$0.enabled }
        let hasAllow = allowOn || allowOff
        let hasDeny = denyOn || denyOff

        // Both kinds of allow beat an exact deny. Only an exact rule occupies the exact key.
        let allowWins = allowOn || rules.contains { rule in
            guard !rule.exact, !rule.denied, rule.enabled,
                  let regex = try? NSRegularExpression(pattern: rule.name) else { return false }
            return regex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil
        }
        let canBlock = !hasDeny && !allowWins
        let canAllow = !hasAllow

        return DomainRuleOffer(
            name: name,
            canBlock: canBlock,
            canAllow: canAllow,
            note: note(
                name: name,
                allowWins: allowWins,
                allowOff: allowOff,
                denyOn: denyOn,
                denyOff: denyOff
            )
        )
    }

    /// Query log Block is only for a lookup Pi-hole allowed, and only when a new deny would take effect.
    public func offersBlock(for outcome: DNSQuery.Outcome) -> Bool {
        outcome == .allowed && canBlock
    }

    /// Query log Allow is only for a lookup Pi-hole blocked, and only when a new allow can be added.
    public func offersAllow(for outcome: DNSQuery.Outcome) -> Bool {
        outcome == .blocked && canAllow
    }

    private static func note(
        name: String,
        allowWins: Bool,
        allowOff: Bool,
        denyOn: Bool,
        denyOff: Bool
    ) -> String? {
        if allowWins {
            return "An allow rule already lets \(name) through."
        }
        if allowOff && denyOff {
            return "Rules for \(name) are off."
        }
        if allowOff {
            return "An allow rule for \(name) is off."
        }
        if denyOff {
            return "A block rule for \(name) is off."
        }
        if denyOn {
            return "\(name) is blocked. Allowing it adds a rule that takes priority."
        }
        return nil
    }
}
