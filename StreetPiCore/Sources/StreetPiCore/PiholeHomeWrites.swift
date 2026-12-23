import Foundation

/// Home-only Pi-hole v6 writes. Paths come from the public FTL OpenAPI specs.
public enum PiholeHomeWrites {
    public static func removeExactRule(named raw: String, denied: Bool) -> PiholeRequest? {
        removeRule(named: raw, denied: denied, exact: true)
    }

    public static func setExactRule(
        named raw: String,
        denied: Bool,
        enabled: Bool,
        comment: String?,
        groups: [Int]
    ) -> PiholeRequest? {
        setRule(
            named: raw,
            denied: denied,
            exact: true,
            enabled: enabled,
            current: DNSDomainRule(
                id: raw, name: raw, denied: denied, exact: true, enabled: enabled,
                comment: comment, groups: groups
            )
        )
    }

    public static func readExactRule(named raw: String, denied: Bool) -> String? {
        readRule(named: raw, denied: denied, exact: true)
    }

    public static func removeRule(named raw: String, denied: Bool, exact: Bool) -> PiholeRequest? {
        guard let path = readRule(named: raw, denied: denied, exact: exact) else { return nil }
        return PiholeRequest(method: "DELETE", path: path, headers: [:], body: nil)
    }

    public static func setRule(
        named raw: String,
        denied: Bool,
        exact: Bool,
        enabled: Bool,
        current: DNSDomainRule
    ) -> PiholeRequest? {
        guard let path = readRule(named: raw, denied: denied, exact: exact) else { return nil }
        let body = json([
            "comment": current.comment as Any? ?? NSNull(),
            "groups": current.groups,
            "enabled": enabled,
        ])
        return PiholeRequest(method: "PUT", path: path, headers: [:], body: body)
    }

    public static func readRule(named raw: String, denied: Bool, exact: Bool) -> String? {
        guard let name = ruleName(raw, exact: exact) else { return nil }
        let type = denied ? "deny" : "allow"
        let kind = exact ? "exact" : "regex"
        return "/api/domains/\(type)/\(kind)/\(PiholePath.segment(name))"
    }

    /// Exact names are normalized. Regex text stays as Pi-hole stored it, including case.
    public static func ruleName(_ raw: String, exact: Bool) -> String? {
        if exact { return DomainName.normalized(raw) }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return text
    }

    public static func addBlockList(address raw: String) -> PiholeRequest? {
        addList(address: raw, kind: "block")
    }

    public static func addAllowList(address raw: String) -> PiholeRequest? {
        addList(address: raw, kind: "allow")
    }

    public static func setBlockList(
        address raw: String,
        enabled: Bool,
        comment: String?,
        groups: [Int]
    ) -> PiholeRequest? {
        setList(address: raw, kind: "block", enabled: enabled, comment: comment, groups: groups)
    }

    public static func setAllowList(
        address raw: String,
        enabled: Bool,
        comment: String?,
        groups: [Int]
    ) -> PiholeRequest? {
        setList(address: raw, kind: "allow", enabled: enabled, comment: comment, groups: groups)
    }

    public static func removeBlockList(address raw: String) -> PiholeRequest? {
        removeList(address: raw, kind: "block")
    }

    public static func removeAllowList(address raw: String) -> PiholeRequest? {
        removeList(address: raw, kind: "allow")
    }

    /// Pi-hole v6 list writes. `type` is the required query parameter from the public lists spec.
    private static func addList(address raw: String, kind: String) -> PiholeRequest? {
        guard let address = LocalNameDraft.listAddress(raw) else { return nil }
        return PiholeRequest(
            method: "POST",
            path: "/api/lists?type=\(kind)",
            headers: [:],
            body: json([
                "address": address,
                "comment": NSNull(),
                "groups": [0],
                "enabled": true,
            ])
        )
    }

    private static func setList(
        address raw: String,
        kind: String,
        enabled: Bool,
        comment: String?,
        groups: [Int]
    ) -> PiholeRequest? {
        guard let address = LocalNameDraft.listAddress(raw) else { return nil }
        return PiholeRequest(
            method: "PUT",
            path: "/api/lists/\(PiholePath.segment(address))?type=\(kind)",
            headers: [:],
            body: json([
                "comment": comment as Any? ?? NSNull(),
                "groups": groups,
                "enabled": enabled,
            ])
        )
    }

    private static func removeList(address raw: String, kind: String) -> PiholeRequest? {
        guard let address = LocalNameDraft.listAddress(raw) else { return nil }
        return PiholeRequest(
            method: "DELETE",
            path: "/api/lists/\(PiholePath.segment(address))?type=\(kind)",
            headers: [:],
            body: nil
        )
    }

    public static func addGroup(named raw: String) -> PiholeRequest? {
        guard let name = LocalNameDraft.group(raw) else { return nil }
        return PiholeRequest(
            method: "POST",
            path: "/api/groups",
            headers: [:],
            body: json(["name": name, "comment": NSNull(), "enabled": true])
        )
    }

    public static func setGroup(
        named raw: String,
        enabled: Bool,
        comment: String?
    ) -> PiholeRequest? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        return PiholeRequest(
            method: "PUT",
            path: "/api/groups/\(PiholePath.segment(name))",
            headers: [:],
            body: json([
                "name": name,
                "comment": comment as Any? ?? NSNull(),
                "enabled": enabled,
            ])
        )
    }

    public static func removeGroup(named raw: String) -> PiholeRequest? {
        guard let name = LocalNameDraft.group(raw) else { return nil }
        return PiholeRequest(
            method: "DELETE",
            path: "/api/groups/\(PiholePath.segment(name))",
            headers: [:],
            body: nil
        )
    }

    public static func addClient(named raw: String, comment: String) -> PiholeRequest? {
        guard let client = LocalNameDraft.client(raw) else { return nil }
        let note = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        return PiholeRequest(
            method: "POST",
            path: "/api/clients",
            headers: [:],
            body: json([
                "client": client,
                "comment": note.isEmpty ? NSNull() : note,
                "groups": [0],
            ])
        )
    }

    public static func setClientComment(
        named raw: String,
        comment: String,
        groups: [Int]
    ) -> PiholeRequest? {
        guard let client = LocalNameDraft.client(raw) else { return nil }
        let note = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        return PiholeRequest(
            method: "PUT",
            path: "/api/clients/\(PiholePath.segment(client))",
            headers: [:],
            body: json([
                "comment": note.isEmpty ? NSNull() : note,
                "groups": groups,
            ])
        )
    }

    public static func removeClient(named raw: String) -> PiholeRequest? {
        guard let client = LocalNameDraft.client(raw) else { return nil }
        return PiholeRequest(
            method: "DELETE",
            path: "/api/clients/\(PiholePath.segment(client))",
            headers: [:],
            body: nil
        )
    }

    /// Config array writes. `restart=false` stores the record. This phone does not reload DNS.
    public static func addHost(record: String) -> PiholeRequest? {
        configItem(method: "PUT", element: "dns/hosts", value: record)
    }

    public static func removeHost(record: String) -> PiholeRequest? {
        configItem(method: "DELETE", element: "dns/hosts", value: record)
    }

    public static func addCNAME(record: String) -> PiholeRequest? {
        configItem(method: "PUT", element: "dns/cnameRecords", value: record)
    }

    public static func removeCNAME(record: String) -> PiholeRequest? {
        configItem(method: "DELETE", element: "dns/cnameRecords", value: record)
    }

    private static func configItem(method: String, element: String, value: String) -> PiholeRequest? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return PiholeRequest(
            method: method,
            path: "/api/config/\(element)/\(PiholePath.segment(trimmed))?restart=false",
            headers: [:],
            body: nil
        )
    }

    private static func json(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
    }
}
