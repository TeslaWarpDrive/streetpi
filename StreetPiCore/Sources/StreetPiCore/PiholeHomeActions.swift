import Foundation

/// Sends one home write, then re-reads Pi-hole. Success needs the fresh read to match.
enum PiholeHomeActions {
    static func perform(_ write: HomeWrite, client: PiholeClient) async throws -> ActionReceipt {
        switch write {
        case .removeExactRule, .setExactRule:
            return try await ruleWrite(write, client: client)
        case .addBlockList, .removeBlockList, .setBlockList:
            return try await listWrite(write, client: client)
        case .addGroup, .removeGroup, .setGroup:
            return try await groupWrite(write, client: client)
        case .addClient, .removeClient, .setClientComment:
            return try await clientWrite(write, client: client)
        case .addHost, .removeHost, .addCNAME, .removeCNAME:
            return try await nameWrite(write, client: client)
        }
    }

    private static func ruleWrite(_ write: HomeWrite, client: PiholeClient) async throws -> ActionReceipt {
        switch write {
        case .removeExactRule(let name, let denied):
            return try await removeRule(name, denied: denied, client: client)
        case .setExactRule(let name, let denied, let enabled):
            return try await setRule(name, denied: denied, enabled: enabled, client: client)
        default:
            throw PiholeProblem.notUnderstood
        }
    }

    private static func listWrite(_ write: HomeWrite, client: PiholeClient) async throws -> ActionReceipt {
        switch write {
        case .addBlockList(let address):
            return try await changeList(address, present: true, enabled: true, client: client) {
                PiholeHomeWrites.addBlockList(address: address)
            }
        case .removeBlockList(let address):
            return try await changeList(address, present: false, enabled: nil, client: client) {
                PiholeHomeWrites.removeBlockList(address: address)
            }
        case .setBlockList(let address, let enabled):
            return try await changeList(address, present: true, enabled: enabled, client: client) {
                let current = try await client.lists().first { $0.address == address && $0.kind == "block" }
                return PiholeHomeWrites.setBlockList(
                    address: address,
                    enabled: enabled,
                    comment: current?.comment,
                    groups: current?.groups ?? [0]
                )
            }
        default:
            throw PiholeProblem.notUnderstood
        }
    }

    private static func groupWrite(_ write: HomeWrite, client: PiholeClient) async throws -> ActionReceipt {
        switch write {
        case .addGroup(let name):
            return try await changeGroup(name, present: true, enabled: true, client: client) {
                PiholeHomeWrites.addGroup(named: name)
            }
        case .removeGroup(let name):
            return try await changeGroup(name, present: false, enabled: nil, client: client) {
                PiholeHomeWrites.removeGroup(named: name)
            }
        case .setGroup(let name, let enabled):
            return try await changeGroup(name, present: true, enabled: enabled, client: client) {
                let current = try await client.groupRecords().first { $0.name == name }
                return PiholeHomeWrites.setGroup(named: name, enabled: enabled, comment: current?.comment)
            }
        default:
            throw PiholeProblem.notUnderstood
        }
    }

    private static func clientWrite(_ write: HomeWrite, client: PiholeClient) async throws -> ActionReceipt {
        switch write {
        case .addClient(let name, let comment):
            return try await changeClient(name, present: true, comment: comment, client: client) {
                PiholeHomeWrites.addClient(named: name, comment: comment)
            }
        case .removeClient(let name):
            return try await changeClient(name, present: false, comment: nil, client: client) {
                PiholeHomeWrites.removeClient(named: name)
            }
        case .setClientComment(let name, let comment):
            return try await changeClient(name, present: true, comment: comment, client: client) {
                let current = try await client.clientRecords().first { $0.client == name }
                return PiholeHomeWrites.setClientComment(
                    named: name,
                    comment: comment,
                    groups: current?.groups ?? [0]
                )
            }
        default:
            throw PiholeProblem.notUnderstood
        }
    }

    private static func nameWrite(_ write: HomeWrite, client: PiholeClient) async throws -> ActionReceipt {
        switch write {
        case .addHost(let address, let hostname):
            guard let record = LocalNameDraft.host(address: address, hostname: hostname) else {
                throw PiholeProblem.invalidDomain
            }
            return try await changeConfig(record: record, present: true, hosts: true, client: client) {
                PiholeHomeWrites.addHost(record: record)
            }
        case .removeHost(let record):
            return try await changeConfig(record: record, present: false, hosts: true, client: client) {
                PiholeHomeWrites.removeHost(record: record)
            }
        case .addCNAME(let alias, let target):
            guard let record = LocalNameDraft.cname(alias: alias, target: target) else {
                throw PiholeProblem.invalidDomain
            }
            return try await changeConfig(record: record, present: true, hosts: false, client: client) {
                PiholeHomeWrites.addCNAME(record: record)
            }
        case .removeCNAME(let record):
            return try await changeConfig(record: record, present: false, hosts: false, client: client) {
                PiholeHomeWrites.removeCNAME(record: record)
            }
        default:
            throw PiholeProblem.notUnderstood
        }
    }

    private static func removeRule(
        _ raw: String, denied: Bool, client: PiholeClient
    ) async throws -> ActionReceipt {
        guard let request = PiholeHomeWrites.removeExactRule(named: raw, denied: denied) else {
            throw PiholeProblem.invalidDomain
        }
        try await client.sendHome(request)
        let name = DomainName.normalized(raw) ?? raw
        let found = try await client.exactRule(named: name, denied: denied)
        guard found == nil else { return PiholeActions.unconfirmed }
        return verified(
            title: "Exact rule removed.",
            detail: "Pi-hole no longer lists \(name).",
            domainName: name,
            domainDetail: "Removed"
        )
    }

    private static func setRule(
        _ raw: String, denied: Bool, enabled: Bool, client: PiholeClient
    ) async throws -> ActionReceipt {
        guard let name = DomainName.normalized(raw) else { throw PiholeProblem.invalidDomain }
        let current = try await client.exactRule(named: name, denied: denied)
        guard let request = PiholeHomeWrites.setExactRule(
            named: name,
            denied: denied,
            enabled: enabled,
            comment: current?.comment,
            groups: current?.groups ?? [0]
        ) else { throw PiholeProblem.invalidDomain }
        try await client.sendHome(request)
        guard let fresh = try await client.exactRule(named: name, denied: denied),
              fresh.enabled == enabled
        else { return PiholeActions.unconfirmed }
        let word = denied ? "Blocked" : "Allowed"
        return verified(
            title: enabled ? "Exact rule is on." : "Exact rule is off.",
            detail: "Pi-hole shows \(name) as \(enabled ? word : "\(word), off").",
            domainName: name,
            domainDetail: enabled ? word : "\(word), off"
        )
    }

    private static func changeList(
        _ address: String,
        present: Bool,
        enabled: Bool?,
        client: PiholeClient,
        request: () async throws -> PiholeRequest?
    ) async throws -> ActionReceipt {
        guard let built = try await request() else { throw PiholeProblem.notUnderstood }
        try await client.sendHome(built)
        let lists = try await client.lists()
        let match = lists.first { $0.address == address && $0.kind == "block" }
        if present {
            guard let match, enabled == nil || match.enabled == enabled else {
                return PiholeActions.unconfirmed
            }
        } else if match != nil {
            return PiholeActions.unconfirmed
        }
        let before = try await client.gravityMark()
        try Task.checkCancellation()
        _ = try await client.updateGravity()
        guard let after = try? await client.gravityMark(), after.lastUpdate > before.lastUpdate else {
            return PiholeActions.unconfirmed
        }
        return ActionReceipt(
            title: "Block lists updated.",
            detail: "Checked the list on the Pi, then the new update time.",
            listsUpdatedAt: Date(timeIntervalSince1970: after.lastUpdate),
            reloadsDesk: true
        )
    }

    private static func changeGroup(
        _ name: String,
        present: Bool,
        enabled: Bool?,
        client: PiholeClient,
        request: () async throws -> PiholeRequest?
    ) async throws -> ActionReceipt {
        guard let built = try await request() else { throw PiholeProblem.notUnderstood }
        try await client.sendHome(built)
        let groups = try await client.groupRecords()
        let match = groups.first { $0.name == name }
        if present {
            guard let match, enabled == nil || match.enabled == enabled else {
                return PiholeActions.unconfirmed
            }
        } else if match != nil {
            return PiholeActions.unconfirmed
        }
        return verified(title: "Group saved.", detail: "Checked the group list on the Pi.")
    }

    private static func changeClient(
        _ name: String,
        present: Bool,
        comment: String?,
        client: PiholeClient,
        request: () async throws -> PiholeRequest?
    ) async throws -> ActionReceipt {
        guard let built = try await request() else { throw PiholeProblem.notUnderstood }
        try await client.sendHome(built)
        let records = try await client.clientRecords()
        let match = records.first { $0.client == name }
        if present {
            guard let match else { return PiholeActions.unconfirmed }
            if let comment {
                let wanted = comment.trimmingCharacters(in: .whitespacesAndNewlines)
                let got = match.comment ?? ""
                guard got == wanted else { return PiholeActions.unconfirmed }
            }
        } else if match != nil {
            return PiholeActions.unconfirmed
        }
        return verified(title: "Client record saved.", detail: "Checked the client records on the Pi.")
    }

    private static func changeConfig(
        record: String,
        present: Bool,
        hosts: Bool,
        client: PiholeClient,
        request: () -> PiholeRequest?
    ) async throws -> ActionReceipt {
        guard let built = request() else { throw PiholeProblem.notUnderstood }
        try await client.sendHome(built)
        let lines = hosts ? try await client.hostLines() : try await client.cnameLines()
        let found = lines.contains(record)
        guard found == present else { return PiholeActions.unconfirmed }
        return verified(
            title: present ? "Local name saved." : "Local name removed.",
            detail: "Checked the local names on the Pi. "
                + "Name lookup may keep the old answer until the Pi reloads DNS. "
                + "This phone does not reload DNS."
        )
    }

    private static func verified(
        title: String,
        detail: String,
        domainName: String? = nil,
        domainDetail: String? = nil
    ) -> ActionReceipt {
        ActionReceipt(
            title: title,
            detail: detail,
            domainName: domainName,
            domainDetail: domainDetail,
            reloadsDesk: true
        )
    }
}
