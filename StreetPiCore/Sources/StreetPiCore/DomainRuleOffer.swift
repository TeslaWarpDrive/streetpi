import Foundation

/// Which exact Pi-hole writes are honest for one name, given the last domain read.
/// POST can add a missing exact rule. It cannot remove, disable, or turn a rule back on.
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
    public static func decide(named raw: String, rules: [NamedRow]) -> DomainRuleOffer? {
        guard let name = DomainName.normalized(raw) else { return nil }
        let matches = rules.filter { DomainName.normalized($0.name) == name }
        let allowOn = matches.contains { $0.detail == "Allowed" }
        let allowOff = matches.contains { $0.detail == "Allowed, off" }
        let denyOn = matches.contains { $0.detail == "Blocked" }
        let denyOff = matches.contains { $0.detail == "Blocked, off" }
        let hasAllow = allowOn || allowOff
        let hasDeny = denyOn || denyOff

        // An enabled allow still wins after a new deny, so Block would not change lookups.
        let canBlock = !hasDeny && !allowOn
        let canAllow = !hasAllow

        return DomainRuleOffer(
            name: name,
            canBlock: canBlock,
            canAllow: canAllow,
            note: note(
                name: name,
                allowOn: allowOn,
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
        allowOn: Bool,
        allowOff: Bool,
        denyOn: Bool,
        denyOff: Bool
    ) -> String? {
        if allowOn {
            return "An allow rule already lets \(name) through. "
                + "This phone cannot remove or turn off that rule."
        }
        if allowOff && denyOff {
            return "Rules for \(name) are off. This phone cannot turn them back on or remove them."
        }
        if allowOff {
            return "An allow rule for \(name) is off. This phone cannot turn it back on or remove it."
        }
        if denyOff {
            return "A block rule for \(name) is off. This phone cannot turn it back on or remove it."
        }
        if denyOn {
            return "\(name) is blocked. Allowing it adds a rule that takes priority. "
                + "This phone cannot remove the block."
        }
        return nil
    }
}
