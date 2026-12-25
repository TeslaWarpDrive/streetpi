import Foundation

/// A HEAD response from this device is separate from the checks run by Kuma on the Pi.
public enum PageCheck: Sendable, Equatable {
    case response(Int)
    case noResponse
    case trustFailed

    public var detail: String {
        switch self {
        case .response(let status):
            let prefix = "HTTP \(status). "
            switch status {
            case 200..<300: return prefix + "The page answered. This checks the address, not its contents."
            case 300..<400: return prefix + "The page redirected. The check stopped there."
            case 401, 403: return prefix + "The server answered but needs access."
            case 405, 501: return prefix + "This server does not support a header check."
            default: return prefix + "The server returned an error."
            }
        case .noResponse: return "No reply from this device’s network. The service may still be running on the Pi."
        case .trustFailed: return "This device could not verify the secure connection."
        }
    }
}
