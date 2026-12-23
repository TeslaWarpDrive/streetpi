import Foundation

public struct DNSRoute: Sendable, Equatable {
    public var method: String
    public var path: String
    public var needsConfigAccess: Bool

    public init(method: String, path: String, needsConfigAccess: Bool) {
        self.method = method
        self.path = path
        self.needsConfigAccess = needsConfigAccess
    }
}

/// Pi-hole v6 paths. Reads stay. Away writes are blocking, deny, allow, and gravity.
/// Home writes use the item paths in `recognizes`. No host, and nothing here opens a connection.
public enum DNSAPI {
    public static let routes: [DNSRoute] = [
        DNSRoute(method: "GET", path: "/api/info/login", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/auth", needsConfigAccess: false),
        DNSRoute(method: "DELETE", path: "/api/auth", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/stats/summary", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/history", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/dns/blocking", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/dns/blocking", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/stats/top_domains", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/stats/top_clients", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/queries", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/logs/dnsmasq", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/clients", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/groups", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/domains/deny", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/domains/deny/exact", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/domains/deny/exact", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/domains/allow", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/domains/allow/exact", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/domains/allow/exact", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/action/gravity", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/lists", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/config/dns/hosts", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/config/dns/cnameRecords", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/config/dns/queryLogging", needsConfigAccess: false),
    ]

    public static var writePaths: [String] {
        routes.filter { $0.method == "POST" || $0.method == "DELETE" || $0.method == "PUT" }.map(\.path)
    }

    /// Exact collection routes, plus the parameterized item paths the home writes use.
    public static func recognizes(method: String, path: String) -> Bool {
        let bare = path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? path
        if routes.contains(where: { $0.method == method && $0.path == bare }) {
            return true
        }
        if method == "GET", bare == "/api/config" { return true }
        if method == "POST", ["/api/lists", "/api/groups", "/api/clients"].contains(bare) {
            return true
        }
        return homeItem(method: method, path: bare)
    }

    private static func homeItem(method: String, path: String) -> Bool {
        guard path.hasPrefix("/api/") else { return false }
        let bits = path.dropFirst("/api/".count).split(separator: "/").map(String.init)
        switch method {
        case "PUT", "DELETE":
            if bits.count == 4, bits[0] == "domains",
               ["allow", "deny"].contains(bits[1]),
               ["exact", "regex"].contains(bits[2]),
               !bits[3].isEmpty {
                return true
            }
            if bits.count == 2, bits[0] == "lists" || bits[0] == "groups" || bits[0] == "clients",
               !bits[1].isEmpty {
                return true
            }
            if bits.count >= 4, bits[0] == "config", bits[1] == "dns",
               bits[2] == "hosts" || bits[2] == "cnameRecords" {
                return true
            }
            return false
        case "GET":
            if bits.count == 4, bits[0] == "domains" { return true }
            if bits.count == 2, ["lists", "groups", "clients"].contains(bits[0]) { return true }
            return false
        default:
            return false
        }
    }
}
