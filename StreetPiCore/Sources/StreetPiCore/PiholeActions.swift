import Foundation

/// Which house actions are sent to Pi-hole. Sign-out and refresh are not writes.
public enum PiholeActionRoute {
    public static func callsTheAPI(_ action: HouseholdAction) -> Bool {
        switch action {
        case .pauseAdBlocking, .resumeAdBlocking, .blockDomain, .allowDomain, .updateBlockLists:
            true
        case .refresh, .signOutOfAdBlocker:
            false
        }
    }
}

/// A successful POST is not proof that the requested state took effect.
public enum PiholeActions {
    public static func perform(
        _ action: HouseholdAction,
        client: PiholeClient
    ) async throws -> ActionReceipt {
        guard PiholeActionRoute.callsTheAPI(action) else { throw PiholeProblem.notUnderstood }
        do {
            switch action {
            case .pauseAdBlocking(let length):
                _ = try await client.pause(seconds: length.seconds)
                return await blockingReceipt(client, requested: length)
            case .resumeAdBlocking:
                _ = try await client.resume()
                return await blockingReceipt(client, requested: nil)
            case .blockDomain(let raw):
                _ = try await client.block(domain: raw)
                return await domainReceipt(raw, denied: true, client: client)
            case .allowDomain(let raw):
                _ = try await client.allow(domain: raw)
                return await domainReceipt(raw, denied: false, client: client)
            case .updateBlockLists:
                let before = try await client.gravityMark()
                try Task.checkCancellation()
                _ = try await client.updateGravity()
                guard let after = try? await client.gravityMark(), after.lastUpdate > before.lastUpdate else {
                    return unconfirmed
                }
                let count = after.domains.flatMap { $0 >= 0 ? " Pi-hole reports \($0) domains." : nil }
                return ActionReceipt(
                    title: "Block lists updated.",
                    detail: "Checked the new update time on the Pi." + (count ?? ""),
                    listsUpdatedAt: Date(timeIntervalSince1970: after.lastUpdate)
                )
            case .refresh, .signOutOfAdBlocker:
                throw PiholeProblem.notUnderstood
            }
        } catch PiholeProblem.offline, PiholeProblem.notUnderstood {
            return unconfirmed
        }
    }

    private static func blockingReceipt(_ client: PiholeClient, requested: PauseLength?) async -> ActionReceipt {
        guard let blocking = try? await client.blocking() else { return unconfirmed }
        if requested == nil, blocking.enabled {
            return ActionReceipt(
                title: "Ad blocking is on.",
                detail: "Checked the blocking switch on the Pi.",
                blocking: blocking
            )
        }
        if let requested, let pause = blocking.pause, pause.seconds <= requested.seconds {
            return ActionReceipt(
                title: "Ad blocking is paused.",
                detail: "The Pi showed \(pause.title) left when checked.",
                blocking: blocking
            )
        }
        var receipt = unconfirmed
        receipt.blocking = blocking
        receipt.detail = blocking.enabled
            ? "The Pi still reports that blocking is on."
            : "Blocking is off. Check the timer or resume blocking now."
        return receipt
    }

    private static func domainReceipt(
        _ raw: String, denied: Bool, client: PiholeClient
    ) async -> ActionReceipt {
        guard let name = DomainName.normalized(raw),
              (try? await client.hasEnabledExactRule(name, denied: denied)) == true
        else { return unconfirmed }
        let list = denied ? "deny" : "allow"
        return ActionReceipt(
            title: "Exact \(list) rule verified.",
            detail: "Pi-hole shows \(name) enabled on the \(list) list. Check the query log after trying the site.",
            domainName: name,
            domainDetail: denied ? "Blocked" : "Allowed"
        )
    }

    public static var unconfirmed: ActionReceipt {
        ActionReceipt(
            title: "Change not verified.",
            detail: "The change may have gone through. Refresh and check the Pi before trying again.",
            pending: true
        )
    }
}
