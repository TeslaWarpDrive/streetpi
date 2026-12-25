import Foundation

extension DNSDesk {
    public func applying(_ action: HouseholdAction) -> DNSDesk {
        var copy = self
        switch action {
        case .pauseAdBlocking(let length):
            copy.blocking = DNSBlocking(enabled: false, pause: length)
        case .resumeAdBlocking:
            copy.blocking = DNSBlocking(enabled: true)
        case .blockDomain(let name):
            copy.upsert(name, detail: "Blocked", exact: true)
        case .allowDomain(let name):
            copy.upsert(name, detail: "Allowed", exact: true)
        case .updateBlockLists:
            copy.listsUpdatedAt = .streetFixtureNow
        case .homeWrite(let write):
            copy.applyHome(write)
        case .refresh, .signOutOfAdBlocker, .houseControl:
            break
        }
        return copy
    }

    /// Applies what the Pi reported. A failed call must not use this.
    public func adopting(_ receipt: ActionReceipt) -> DNSDesk {
        var copy = self
        if let blocking = receipt.blocking {
            copy.blocking = blocking
        }
        if let name = receipt.domainName, let detail = receipt.domainDetail {
            if detail == "Removed" {
                copy.removeNamedRule(name, exact: receipt.domainExact, denied: receipt.domainDenied)
            } else {
                // Block and Allow write an exact rule. A nil kind on that receipt is still exact.
                copy.upsert(name, detail: detail, exact: receipt.domainExact ?? true)
            }
        }
        if let updated = receipt.listsUpdatedAt {
            copy.listsUpdatedAt = updated
            copy.listsUpdateKnown = true
        }
        return copy
    }

    private mutating func upsert(_ name: String, detail: String, exact: Bool? = nil) {
        if let exact, !domainRules.isEmpty {
            let denied = detail.hasPrefix("Blocked")
            let enabled = !detail.hasSuffix(", off")
            let stored = exact ? (DomainName.normalized(name) ?? name) : name
            var rules = domainRules
            if let index = rules.firstIndex(where: {
                matches($0, name: stored, exact: exact) && $0.denied == denied
            }) {
                rules[index].enabled = enabled
            } else {
                rules.append(
                    DNSDomainRule(
                        id: "\(denied ? "deny" : "allow")-\(exact ? "exact" : "regex")-\(stored)",
                        name: stored,
                        denied: denied,
                        exact: exact,
                        enabled: enabled
                    )
                )
            }
            domainRules = rules
            domains = rules.map(\.row)
            return
        }
        if let index = domains.firstIndex(where: {
            $0.name == name && ($0.detail == detail || $0.detail == "\(detail), off")
        }) {
            domains[index].detail = detail
        } else {
            domains.append(NamedRow(id: "\(detail)-\(name)", name: name, detail: detail))
        }
    }

    private mutating func removeNamedRule(_ name: String, exact: Bool?, denied: Bool?) {
        if let exact {
            let kept = domainRules.filter { rule in
                if let denied, rule.denied != denied { return true }
                return !matches(rule, name: name, exact: exact)
            }
            domainRules = kept
            domains = kept.map(\.row)
            return
        }
        domains.removeAll { DomainName.normalized($0.name) == DomainName.normalized(name) }
        domainRules.removeAll { DomainName.normalized($0.name) == DomainName.normalized(name) && $0.exact }
    }

    private func matches(_ rule: DNSDomainRule, name: String, exact: Bool) -> Bool {
        guard rule.exact == exact else { return false }
        if exact {
            return DomainName.normalized(rule.name) == DomainName.normalized(name)
        }
        return rule.name == name
    }

    private mutating func applyHome(_ write: HomeWrite) {
        switch write {
        case .removeRule, .setRule:
            applyRule(write)
        case .addBlockList, .removeBlockList, .setBlockList, .addAllowList, .removeAllowList, .setAllowList:
            applyList(write)
        case .addGroup, .removeGroup, .setGroup:
            applyGroup(write)
        case .addClient, .removeClient, .setClientComment:
            applyClient(write)
        case .addHost, .removeHost, .addCNAME, .removeCNAME:
            applyName(write)
        }
    }

    private mutating func applyRule(_ write: HomeWrite) {
        switch write {
        case .removeRule(let name, let denied, let exact):
            removeNamedRule(name, exact: exact, denied: denied)
        case .setRule(let name, let denied, let exact, let enabled):
            let word = denied ? "Blocked" : "Allowed"
            upsert(name, detail: enabled ? word : "\(word), off", exact: exact)
        default:
            break
        }
    }

    private mutating func applyList(_ write: HomeWrite) {
        switch write {
        case .addBlockList(let address):
            lists.append(
                DNSListRow(
                    id: "block-\(address)",
                    name: address,
                    host: address,
                    enabled: true,
                    address: address,
                    kind: "block"
                )
            )
        case .addAllowList(let address):
            lists.append(
                DNSListRow(
                    id: "allow-\(address)",
                    name: address,
                    host: address,
                    enabled: true,
                    address: address,
                    kind: "allow"
                )
            )
        case .removeBlockList(let address):
            lists.removeAll { $0.address == address && $0.kind == "block" }
        case .removeAllowList(let address):
            lists.removeAll { $0.address == address && $0.kind == "allow" }
        case .setBlockList(let address, let enabled):
            if let index = lists.firstIndex(where: { $0.address == address && $0.kind == "block" }) {
                lists[index].enabled = enabled
            }
        case .setAllowList(let address, let enabled):
            if let index = lists.firstIndex(where: { $0.address == address && $0.kind == "allow" }) {
                lists[index].enabled = enabled
            }
        default:
            break
        }
    }

    private mutating func applyGroup(_ write: HomeWrite) {
        switch write {
        case .addGroup(let name):
            groupRecords.append(
                DNSGroupRecord(id: name, name: name, comment: nil, enabled: true, groupID: groupRecords.count)
            )
        case .removeGroup(let name):
            groupRecords.removeAll { $0.name == name && !$0.isDefault }
        case .setGroup(let name, let enabled):
            if let index = groupRecords.firstIndex(where: { $0.name == name }) {
                groupRecords[index].enabled = enabled
            }
        default:
            break
        }
        groups = groupRecords.map(\.row)
    }

    private mutating func applyClient(_ write: HomeWrite) {
        switch write {
        case .addClient(let name, let comment):
            clientRecords.append(DNSClientRecord(client: name, name: nil, comment: comment, groups: [0]))
        case .removeClient(let name):
            clientRecords.removeAll { $0.client == name }
        case .setClientComment(let name, let comment):
            if let index = clientRecords.firstIndex(where: { $0.client == name }) {
                clientRecords[index].comment = comment
            }
        default:
            break
        }
    }

    private mutating func applyName(_ write: HomeWrite) {
        switch write {
        case .addHost(let address, let hostname):
            if let record = LocalNameDraft.host(address: address, hostname: hostname) {
                hostRecords.append(DNSHostRecord(record: record, address: address, hostname: hostname))
            }
        case .removeHost(let record):
            hostRecords.removeAll { $0.record == record }
        case .addCNAME(let alias, let target):
            if let record = LocalNameDraft.cname(alias: alias, target: target) {
                cnameRecords.append(DNSCnameRecord(record: record, alias: alias, target: target))
            }
        case .removeCNAME(let record):
            cnameRecords.removeAll { $0.record == record }
        default:
            break
        }
        hosts = hostRecords.map(\.row)
        cnames = cnameRecords.map(\.row)
    }
}
