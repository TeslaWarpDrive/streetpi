import Foundation

/// Which house actions are sent to Pi-hole. Sign-out and refresh are not writes.
public enum PiholeActionRoute {
    public static func callsTheAPI(_ action: HouseholdAction) -> Bool {
        switch action {
        case .pauseAdBlocking, .resumeAdBlocking, .blockDomain, .allowDomain, .updateBlockLists,
             .homeWrite:
            true
        case .refresh, .signOutOfAdBlocker, .houseControl:
            false
        }
    }
}

/// A successful POST is not proof that the requested state took effect.
public enum PiholeActions {
    public static func perform(
        _ action: HouseholdAction,
        client: PiholeClient,
        awayGravity: AwayGravityFlow? = nil
    ) async throws -> ActionReceipt {
        let started = ContinuousClock.now
        do {
            switch action {
            case .pauseAdBlocking(let length):
                _ = try await client.pause(seconds: length.seconds)
                return await blockingReceipt(client, requested: length, started: started)
            case .resumeAdBlocking:
                _ = try await client.resume()
                return await blockingReceipt(client, requested: nil, started: started)
            case .blockDomain(let raw):
                _ = try await client.block(domain: raw)
                return await domainReceipt(raw, denied: true, client: client)
            case .allowDomain(let raw):
                _ = try await client.allow(domain: raw)
                return await domainReceipt(raw, denied: false, client: client)
            case .homeWrite(let write):
                if write.draftRefusal != nil { throw PiholeProblem.invalidDraft }
                return try await PiholeHomeActions.perform(write, client: client, awayGravity: awayGravity)
            case .updateBlockLists:
                return try await updateLists(client: client, awayGravity: awayGravity)
            case .refresh, .signOutOfAdBlocker, .houseControl:
                break
            }
        } catch PiholeProblem.offline, PiholeProblem.notUnderstood {
            return unconfirmed
        }
        throw PiholeProblem.notUnderstood
    }

    static func updateLists(client: PiholeClient, awayGravity: AwayGravityFlow?) async throws -> ActionReceipt {
        if let awayGravity { return try await awayGravity.run() }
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
    }

    private static func blockingReceipt(
        _ client: PiholeClient, requested: PauseLength?, started: ContinuousClock.Instant
    ) async -> ActionReceipt {
        guard let blocking = try? await client.blocking() else { return unconfirmed }
        if requested == nil, blocking.enabled {
            return ActionReceipt(
                title: "Ad blocking is on.",
                detail: "Checked the blocking switch on the Pi.",
                blocking: blocking
            )
        }
        // Allow for time spent in flight and Pi-hole rounding fractional seconds down.
        let elapsed = Int(started.duration(to: .now).components.seconds)
        if let requested, let pause = blocking.pause,
           (requested.seconds - elapsed - 1...requested.seconds).contains(pause.seconds) {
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
            domainDetail: denied ? "Blocked" : "Allowed",
            domainExact: true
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
