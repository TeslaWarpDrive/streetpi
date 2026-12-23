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
            copy.upsert(name, detail: "Blocked")
        case .allowDomain(let name):
            copy.upsert(name, detail: "Allowed")
        case .updateBlockLists:
            copy.listsUpdatedAt = .streetFixtureNow
        case .homeWrite(let write):
            copy.applyHome(write)
        case .refresh, .signOutOfAdBlocker:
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
                copy.domains.removeAll { DomainName.normalized($0.name) == DomainName.normalized(name) }
            } else {
                copy.upsert(name, detail: detail)
            }
        }
        if let updated = receipt.listsUpdatedAt {
            copy.listsUpdatedAt = updated
            copy.listsUpdateKnown = true
        }
        return copy
    }

    private mutating func upsert(_ name: String, detail: String) {
        if let index = domains.firstIndex(where: {
            $0.name == name && ($0.detail == detail || $0.detail == "\(detail), off")
        }) {
            domains[index].detail = detail
        } else {
            domains.append(NamedRow(id: "\(detail)-\(name)", name: name, detail: detail))
        }
    }

    private mutating func applyHome(_ write: HomeWrite) {
        switch write {
        case .removeExactRule, .setExactRule:
            applyRule(write)
        case .addBlockList, .removeBlockList, .setBlockList:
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
        case .removeExactRule(let name, _):
            domains.removeAll { DomainName.normalized($0.name) == DomainName.normalized(name) }
        case .setExactRule(let name, let denied, let enabled):
            let word = denied ? "Blocked" : "Allowed"
            upsert(name, detail: enabled ? word : "\(word), off")
        default:
            break
        }
    }

    private mutating func applyList(_ write: HomeWrite) {
        switch write {
        case .addBlockList(let address):
            lists.append(
                DNSListRow(
                    id: address, name: address, host: address, enabled: true, address: address, kind: "block"
                )
            )
        case .removeBlockList(let address):
            lists.removeAll { $0.address == address }
        case .setBlockList(let address, let enabled):
            if let index = lists.firstIndex(where: { $0.address == address }) {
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
