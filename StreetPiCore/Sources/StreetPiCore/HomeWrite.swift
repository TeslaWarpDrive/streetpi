import Foundation

/// Pi-hole writes the home session can already reach. The away allowlist does not permit them.
public enum HomeWrite: Sendable, Equatable {
    case removeExactRule(named: String, denied: Bool)
    case setExactRule(named: String, denied: Bool, enabled: Bool)
    case addBlockList(address: String)
    case removeBlockList(address: String)
    case setBlockList(address: String, enabled: Bool)
    case addGroup(named: String)
    case removeGroup(named: String)
    case setGroup(named: String, enabled: Bool)
    case addClient(named: String, comment: String)
    case removeClient(named: String)
    case setClientComment(named: String, comment: String)
    case addHost(address: String, hostname: String)
    case removeHost(record: String)
    case addCNAME(alias: String, target: String)
    case removeCNAME(record: String)

    public var confirmation: String {
        switch self {
        case .removeExactRule(let name, let denied):
            let list = denied ? "block" : "allow"
            return "The exact \(list) rule for \(name) will be removed for the whole house."
        case .setExactRule(let name, let denied, let enabled):
            let list = denied ? "block" : "allow"
            let state = enabled ? "on" : "off"
            return "The exact \(list) rule for \(name) will turn \(state) for the whole house."
        case .addBlockList(let address):
            return "\(address) will be added to the block lists, then the lists will update."
        case .removeBlockList(let address):
            return "\(address) will be removed from the block lists, then the lists will update."
        case .setBlockList(let address, let enabled):
            let state = enabled ? "on" : "off"
            return "\(address) will turn \(state), then the lists will update."
        case .addGroup(let name):
            return "The group \(name) will be added."
        case .removeGroup(let name):
            return "The group \(name) will be removed."
        case .setGroup(let name, let enabled):
            let state = enabled ? "on" : "off"
            return "The group \(name) will turn \(state)."
        case .addClient(let name, _):
            return "The client record \(name) will be added."
        case .removeClient(let name):
            return "The client record \(name) will be removed."
        case .setClientComment(let name, _):
            return "The comment for \(name) will change."
        case .addHost(let address, let hostname):
            return "\(hostname) will point at \(address) on the house Pi."
        case .removeHost(let record):
            return "The local address \(record) will be removed."
        case .addCNAME(let alias, let target):
            return "\(alias) will point at \(target) on the house Pi."
        case .removeCNAME(let record):
            return "The other name \(record) will be removed."
        }
    }
}

extension HouseholdAction {
    public var homeOnly: Bool {
        if case .homeWrite = self { return true }
        return false
    }
}
