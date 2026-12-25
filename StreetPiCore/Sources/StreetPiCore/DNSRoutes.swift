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

/// Pi-hole v6 routes shared by both live connections.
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
        DNSRoute(method: "POST", path: "/api/clients", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/groups", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/groups", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/domains/deny", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/domains/deny/exact", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/domains/deny/exact", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/domains/allow", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/domains/allow/exact", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/domains/allow/exact", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/action/gravity", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/lists", needsConfigAccess: false),
        DNSRoute(method: "POST", path: "/api/lists", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/config/dns/hosts", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/config/dns/cnameRecords", needsConfigAccess: false),
        DNSRoute(method: "GET", path: "/api/config/dns/queryLogging", needsConfigAccess: false),
    ]

    public static var writePaths: [String] {
        routes.filter { $0.method == "POST" || $0.method == "DELETE" || $0.method == "PUT" }.map(\.path)
    }

    /// Each prefix takes one nonempty, percent-encoded item.
    static let itemRoutes: [DNSRoute] = [
        "/api/domains/deny/exact/", "/api/domains/deny/regex/",
        "/api/domains/allow/exact/", "/api/domains/allow/regex/",
        "/api/lists/", "/api/groups/", "/api/clients/",
        "/api/config/dns/hosts/", "/api/config/dns/cnameRecords/",
    ].flatMap { prefix in
        let methods = prefix.hasPrefix("/api/domains/") ? ["GET", "PUT", "DELETE"] : ["PUT", "DELETE"]
        return methods.map { DNSRoute(method: $0, path: prefix, needsConfigAccess: prefix.hasPrefix("/api/config/")) }
    }

    public static func recognizes(method: String, path: String) -> Bool {
        let bare = String(path.prefix { $0 != "?" })
        if routes.contains(where: { $0.method == method && $0.path == bare }) {
            return true
        }
        // Optional home permission probe. The gateway does not expose the full configuration.
        if method == "GET", bare == "/api/config" { return true }
        return itemRoutes.contains { route in
            guard route.method == method, bare.hasPrefix(route.path) else { return false }
            let item = bare.dropFirst(route.path.count)
            return !item.isEmpty && !item.contains("/")
        }
    }
}
