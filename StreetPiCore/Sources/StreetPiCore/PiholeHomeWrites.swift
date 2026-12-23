import Foundation

/// Home-only Pi-hole v6 writes. Paths come from the public FTL OpenAPI specs.
public enum PiholeHomeWrites {
    public static func removeExactRule(named raw: String, denied: Bool) -> PiholeRequest? {
        guard let name = DomainName.normalized(raw) else { return nil }
        let type = denied ? "deny" : "allow"
        return PiholeRequest(
            method: "DELETE",
            path: "/api/domains/\(type)/exact/\(PiholePath.segment(name))",
            headers: [:],
            body: nil
        )
    }

    public static func setExactRule(
        named raw: String,
        denied: Bool,
        enabled: Bool,
        comment: String?,
        groups: [Int]
    ) -> PiholeRequest? {
        guard let name = DomainName.normalized(raw) else { return nil }
        let type = denied ? "deny" : "allow"
        let body = json([
            "comment": comment as Any? ?? NSNull(),
            "groups": groups,
            "enabled": enabled,
        ])
        return PiholeRequest(
            method: "PUT",
            path: "/api/domains/\(type)/exact/\(PiholePath.segment(name))",
            headers: [:],
            body: body
        )
    }

    public static func readExactRule(named raw: String, denied: Bool) -> String? {
        guard let name = DomainName.normalized(raw) else { return nil }
        let type = denied ? "deny" : "allow"
        return "/api/domains/\(type)/exact/\(PiholePath.segment(name))"
    }

    public static func addBlockList(address raw: String) -> PiholeRequest? {
        guard let address = LocalNameDraft.listAddress(raw) else { return nil }
        return PiholeRequest(
            method: "POST",
            path: "/api/lists?type=block",
            headers: [:],
            body: json([
                "address": address,
                "comment": NSNull(),
                "groups": [0],
                "enabled": true,
            ])
        )
    }

    public static func setBlockList(
        address raw: String,
        enabled: Bool,
        comment: String?,
        groups: [Int]
    ) -> PiholeRequest? {
        guard let address = LocalNameDraft.listAddress(raw) else { return nil }
        return PiholeRequest(
            method: "PUT",
            path: "/api/lists/\(PiholePath.segment(address))?type=block",
            headers: [:],
            body: json([
                "comment": comment as Any? ?? NSNull(),
                "groups": groups,
                "enabled": enabled,
            ])
        )
    }

    public static func removeBlockList(address raw: String) -> PiholeRequest? {
        guard let address = LocalNameDraft.listAddress(raw) else { return nil }
        return PiholeRequest(
            method: "DELETE",
            path: "/api/lists/\(PiholePath.segment(address))?type=block",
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
