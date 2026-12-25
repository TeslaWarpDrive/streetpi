import Foundation

public struct DNSDomainRule: Sendable, Equatable, Identifiable, Codable {
    public var id: String
    public var name: String
    public var denied: Bool
    public var exact: Bool
    public var enabled: Bool
    public var comment: String?
    public var groups: [Int]

    public init(
        id: String,
        name: String,
        denied: Bool,
        exact: Bool,
        enabled: Bool,
        comment: String? = nil,
        groups: [Int] = [0]
    ) {
        self.id = id
        self.name = name
        self.denied = denied
        self.exact = exact
        self.enabled = enabled
        self.comment = comment
        self.groups = groups
    }

    public var detail: String {
        let word = denied ? "Blocked" : "Allowed"
        return enabled ? word : "\(word), off"
    }

    public var row: NamedRow {
        NamedRow(id: id, name: name, detail: detail)
    }
}

public struct DNSGroupRecord: Sendable, Equatable, Identifiable, Codable {
    public var id: String
    public var name: String
    public var comment: String?
    public var enabled: Bool
    public var groupID: Int

    public init(id: String, name: String, comment: String?, enabled: Bool, groupID: Int) {
        self.id = id
        self.name = name
        self.comment = comment
        self.enabled = enabled
        self.groupID = groupID
    }

    public var isDefault: Bool { groupID == 0 || name == "Default" }

    public var row: NamedRow {
        let note: String
        if let comment, !comment.isEmpty {
            note = comment
        } else {
            note = enabled ? "On" : "Off"
        }
        return NamedRow(id: id, name: name, detail: enabled ? note : "\(note) · Off")
    }
}

public struct DNSClientRecord: Sendable, Equatable, Identifiable, Codable {
    public var id: String { client }
    public var client: String
    public var name: String?
    public var comment: String?
    public var groups: [Int]

    public init(client: String, name: String?, comment: String?, groups: [Int] = [0]) {
        self.client = client
        self.name = name
        self.comment = comment
        self.groups = groups
    }

    public var title: String {
        if let name, !name.isEmpty { return name }
        return client
    }

    public var detail: String {
        if let comment, !comment.isEmpty { return "\(client) · \(comment)" }
        return client
    }
}

public struct DNSHostRecord: Sendable, Equatable, Identifiable, Codable {
    public var id: String { record }
    public var record: String
    public var address: String
    public var hostname: String

    public init(record: String, address: String, hostname: String) {
        self.record = record
        self.address = address
        self.hostname = hostname
    }

    public var row: NamedRow {
        NamedRow(id: record, name: hostname, detail: address)
    }
}

public struct DNSCnameRecord: Sendable, Equatable, Identifiable, Codable {
    public var id: String { record }
    public var record: String
    public var alias: String
    public var target: String

    public init(record: String, alias: String, target: String) {
        self.record = record
        self.alias = alias
        self.target = target
    }

    public var row: NamedRow {
        NamedRow(id: record, name: alias, detail: target)
    }
}

public enum LocalNameDraft {
    public static func host(address: String, hostname: String) -> String? {
        let ip = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard looksLikeAddress(ip), let name = DomainName.normalized(hostname) ?? localName(hostname) else {
            return nil
        }
        return "\(ip) \(name)"
    }

    public static func cname(alias: String, target: String) -> String? {
        guard let left = DomainName.normalized(alias) ?? localName(alias),
              let right = DomainName.normalized(target) ?? localName(target)
        else { return nil }
        return "\(left),\(right)"
    }

    public static func client(_ raw: String) -> String? {
        clientRefusal(raw) == nil ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }

    public static func group(_ raw: String) -> String? {
        groupRefusal(raw) == nil ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }

    public static func clientRefusal(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "Enter a client record." }
        if text.contains(" ") { return "A client record cannot contain a space." }
        if text.count > 253 { return "Use a client record of 253 characters or fewer." }
        return nil
    }

    public static func groupRefusal(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return "Enter a group name." }
        if text == "Default" { return "Default is already the house group. Choose another name." }
        if text.count > 50 { return "Use a group name of 50 characters or fewer." }
        return nil
    }

    public static func listAddress(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        return text
    }

    private static func localName(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard (1...253).contains(name.count), name.contains(".") else { return nil }
        let allowed = CharacterSet.lowercaseLetters
            .union(.decimalDigits)
            .union(CharacterSet(charactersIn: ".-"))
        guard name.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return name
    }

    private static func looksLikeAddress(_ text: String) -> Bool {
        if text.contains(":") { return text.count >= 2 }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            guard let value = Int(part), (0...255).contains(value) else { return false }
            return String(value) == part || part == "0"
        }
    }
}
