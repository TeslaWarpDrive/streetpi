import Foundation

/// Sends one home write, then re-reads Pi-hole. Success needs the fresh read to match.
enum PiholeHomeActions {
    static func perform(
        _ write: HomeWrite, client: PiholeClient, awayGravity: AwayGravityFlow?
    ) async throws -> ActionReceipt {
        switch write {
        case .removeRule, .setRule:
            return try await ruleWrite(write, client: client)
        case .addBlockList, .removeBlockList, .setBlockList, .addAllowList, .removeAllowList, .setAllowList:
            return try await listWrite(write, client: client, awayGravity: awayGravity)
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
        case .removeRule(let name, let denied, let exact):
            return try await removeRule(name, denied: denied, exact: exact, client: client)
        case .setRule(let name, let denied, let exact, let enabled):
            return try await setRule(name, denied: denied, exact: exact, enabled: enabled, client: client)
        default:
            throw PiholeProblem.notUnderstood
        }
    }

    private static func listWrite(
        _ write: HomeWrite, client: PiholeClient, awayGravity: AwayGravityFlow?
    ) async throws -> ActionReceipt {
        switch write {
        case .addBlockList(let address):
            return try await changeList(
                ListChange(address: address, kind: "block", present: true, enabled: true),
                client: client, awayGravity: awayGravity
            ) {
                PiholeHomeWrites.addBlockList(address: address)
            }
        case .removeBlockList(let address):
            return try await changeList(
                ListChange(address: address, kind: "block", present: false, enabled: nil),
                client: client, awayGravity: awayGravity
            ) {
                PiholeHomeWrites.removeBlockList(address: address)
            }
        case .setBlockList(let address, let enabled):
            return try await changeList(
                ListChange(address: address, kind: "block", present: true, enabled: enabled),
                client: client, awayGravity: awayGravity
            ) {
                guard let current = try await client.managedLists().first(where: {
                    $0.address == address && $0.type == "block"
                }), let groups = current.groups else { throw PiholeProblem.notUnderstood }
                return PiholeHomeWrites.setBlockList(
                    address: address,
                    enabled: enabled,
                    comment: current.comment,
                    groups: groups
                )
            }
        case .addAllowList(let address):
            return try await changeList(
                ListChange(address: address, kind: "allow", present: true, enabled: true),
                client: client, awayGravity: awayGravity
            ) {
                PiholeHomeWrites.addAllowList(address: address)
            }
        case .removeAllowList(let address):
            return try await changeList(
                ListChange(address: address, kind: "allow", present: false, enabled: nil),
                client: client, awayGravity: awayGravity
            ) {
                PiholeHomeWrites.removeAllowList(address: address)
            }
        case .setAllowList(let address, let enabled):
            return try await changeList(
                ListChange(address: address, kind: "allow", present: true, enabled: enabled),
                client: client, awayGravity: awayGravity
            ) {
                guard let current = try await client.managedLists().first(where: {
                    $0.address == address && $0.type == "allow"
                }), let groups = current.groups else { throw PiholeProblem.notUnderstood }
                return PiholeHomeWrites.setAllowList(
                    address: address,
                    enabled: enabled,
                    comment: current.comment,
                    groups: groups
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
                guard let current = try await client.managedGroups().first(where: { $0.name == name })
                else { throw PiholeProblem.notUnderstood }
                return PiholeHomeWrites.setGroup(named: name, enabled: enabled, comment: current.comment)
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
                guard let groups = try await client.managedClients().first(where: { $0.client == name })?.groups
                else { throw PiholeProblem.notUnderstood }
                return PiholeHomeWrites.setClientComment(named: name, comment: comment, groups: groups)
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
        _ raw: String, denied: Bool, exact: Bool, client: PiholeClient
    ) async throws -> ActionReceipt {
        guard let name = PiholeHomeWrites.ruleName(raw, exact: exact),
              let request = PiholeHomeWrites.removeRule(named: name, denied: denied, exact: exact)
        else { throw PiholeProblem.invalidDomain }
        try await client.sendHome(request)
        let found = try await client.domainRule(named: name, denied: denied, exact: exact)
        guard found == nil else { return PiholeActions.unconfirmed }
        let kind = exact ? "Exact" : "Regex"
        return verified(
            title: "\(kind) rule removed.",
            detail: "Pi-hole no longer lists \(name).",
            domainName: name,
            domainDetail: "Removed",
            domainExact: exact,
            domainDenied: denied
        )
    }

    private static func setRule(
        _ raw: String, denied: Bool, exact: Bool, enabled: Bool, client: PiholeClient
    ) async throws -> ActionReceipt {
        guard let name = PiholeHomeWrites.ruleName(raw, exact: exact) else {
            throw PiholeProblem.invalidDomain
        }
        guard let current = try await client.domainRule(named: name, denied: denied, exact: exact, forEdit: true)
        else { return PiholeActions.unconfirmed }
        guard let request = PiholeHomeWrites.setRule(
            named: name,
            denied: denied,
            exact: exact,
            enabled: enabled,
            current: current
        ) else { throw PiholeProblem.invalidDomain }
        try await client.sendHome(request)
        guard let fresh = try await client.domainRule(named: name, denied: denied, exact: exact),
              fresh.enabled == enabled
        else { return PiholeActions.unconfirmed }
        let word = denied ? "Blocked" : "Allowed"
        let kind = exact ? "Exact" : "Regex"
        return verified(
            title: enabled ? "\(kind) rule is on." : "\(kind) rule is off.",
            detail: "Pi-hole shows \(name) as \(enabled ? word : "\(word), off").",
            domainName: name,
            domainDetail: enabled ? word : "\(word), off",
            domainExact: exact
        )
    }

    private static func changeList(
        _ change: ListChange,
        client: PiholeClient,
        awayGravity: AwayGravityFlow?,
        request: () async throws -> PiholeRequest?
    ) async throws -> ActionReceipt {
        guard let built = try await request() else { throw PiholeProblem.notUnderstood }
        try await client.sendHome(built)
        let lists = try await client.managedLists()
        let match = lists.first(where: change.matches)
        if change.present {
            guard let match, change.enabled == nil || match.enabled == change.enabled else {
                return PiholeActions.unconfirmed
            }
        } else if match != nil {
            return PiholeActions.unconfirmed
        }
        try Task.checkCancellation()
        let gravity = try await PiholeActions.updateLists(client: client, awayGravity: awayGravity)
        guard let updatedAt = gravity.listsUpdatedAt else { return gravity }
        if change.enabled == true {
            guard let fresh = try await client.managedLists().first(where: change.matches),
                  fresh.enabled, fresh.hasUsableCopy else { return PiholeActions.unconfirmed }
        }
        let title = change.kind == "allow" ? "Allow lists updated." : "Block lists updated."
        return ActionReceipt(
            title: title,
            detail: "Checked the list on the Pi, then the new update time.",
            listsUpdatedAt: updatedAt,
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
        guard let built = try await request() else { throw PiholeProblem.invalidDraft }
        try await client.sendHome(built)
        let groups = try await client.managedGroups()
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
        guard let built = try await request() else { throw PiholeProblem.invalidDraft }
        try await client.sendHome(built)
        let records = try await client.managedClients()
        let match = records.first { $0.client == name }
        if present {
            guard let match else { return PiholeActions.unconfirmed }
            if let comment {
                let wanted = comment.trimmingCharacters(in: .whitespacesAndNewlines)
                let got = match.comment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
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
        domainDetail: String? = nil,
        domainExact: Bool? = nil,
        domainDenied: Bool? = nil
    ) -> ActionReceipt {
        ActionReceipt(
            title: title,
            detail: detail,
            domainName: domainName,
            domainDetail: domainDetail,
            domainExact: domainExact,
            domainDenied: domainDenied,
            reloadsDesk: true
        )
    }
}

struct ManagedList: Decodable {
    let address: String
    let type: String
    let enabled: Bool
    let comment: String?
    let groups: [Int]?
    let status: Int?

    // Updated, unchanged, or a failed download with the previous copy still in use.
    var hasUsableCopy: Bool { status == 1 || status == 2 || status == 3 }
}

struct ManagedGroup: Decodable {
    let name: String
    let enabled: Bool
    let comment: String?
}

struct ManagedClient: Decodable {
    let client: String
    let comment: String?
    let groups: [Int]?
}

private struct ListChange {
    var address: String
    var kind: String
    var present: Bool
    var enabled: Bool?

    func matches(_ list: ManagedList) -> Bool {
        list.address == address && list.type == kind
    }
}
