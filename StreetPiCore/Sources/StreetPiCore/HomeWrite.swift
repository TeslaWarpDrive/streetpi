import Foundation

/// Pi-hole management actions shared by both live connections.
public enum HomeWrite: Sendable, Equatable {
    case removeRule(named: String, denied: Bool, exact: Bool)
    case setRule(named: String, denied: Bool, exact: Bool, enabled: Bool)
    case addBlockList(address: String)
    case removeBlockList(address: String)
    case setBlockList(address: String, enabled: Bool)
    case addAllowList(address: String)
    case removeAllowList(address: String)
    case setAllowList(address: String, enabled: Bool)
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
        case .removeRule(let name, let denied, let exact):
            let list = denied ? "block" : "allow"
            let kind = exact ? "exact" : "regex"
            return "The \(kind) \(list) rule for \(name) will be removed for the whole house."
        case .setRule(let name, let denied, let exact, let enabled):
            let list = denied ? "block" : "allow"
            let kind = exact ? "exact" : "regex"
            let state = enabled ? "on" : "off"
            return "The \(kind) \(list) rule for \(name) will turn \(state) for the whole house."
        case .addBlockList(let address):
            return "\(address) will be added to the block lists, then the lists will update."
        case .removeBlockList(let address):
            return "\(address) will be removed from the block lists, then the lists will update."
        case .setBlockList(let address, let enabled):
            let state = enabled ? "on" : "off"
            return "\(address) will turn \(state), then the lists will update."
        case .addAllowList(let address):
            return "\(address) will be added to the allow lists, then the lists will update."
        case .removeAllowList(let address):
            return "\(address) will be removed from the allow lists, then the lists will update."
        case .setAllowList(let address, let enabled):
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
        case .setClientComment(let name, let comment):
            if comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "The comment for \(name) will be cleared."
            }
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

    /// Why this draft must not be confirmed or sent. Nil when the write can proceed.
    public var draftRefusal: String? {
        switch self {
        case .addGroup(let name), .removeGroup(let name):
            LocalNameDraft.groupRefusal(name)
        case .addClient(let name, _), .removeClient(let name), .setClientComment(let name, _):
            LocalNameDraft.clientRefusal(name)
        default:
            nil
        }
    }
}

extension HouseholdAction {
    public var draftRefusal: String? {
        if case .homeWrite(let write) = self { return write.draftRefusal }
        return nil
    }

    public var runsGravity: Bool {
        switch self {
        case .updateBlockLists, .homeWrite(.addBlockList), .homeWrite(.removeBlockList),
             .homeWrite(.setBlockList), .homeWrite(.addAllowList), .homeWrite(.removeAllowList),
             .homeWrite(.setAllowList):
            true
        default:
            false
        }
    }
}
