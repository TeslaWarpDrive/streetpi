import Foundation
import StreetPiCore

extension RootView {
    func performLive(_ action: HouseholdAction) async {
        let identity = refreshIdentity()
        defer { pending = nil }
        guard let client = await preparedClient(), identity == refreshIdentity(), pending == action else {
            actionNotice = ActionNotice(problem: .needsSignIn)
            return
        }
        do {
            let receipt = try await PiholeActions.perform(action, client: client)
            guard identity == refreshIdentity() else {
                actionNotice = ActionNotice(receipt: PiholeActions.unconfirmed)
                return
            }
            publish(receipt)
        } catch let problem as PiholeProblem {
            actionNotice = ActionNotice(problem: problem)
        } catch {
            actionNotice = ActionNotice(receipt: PiholeActions.unconfirmed)
        }
    }

    func publish(_ receipt: ActionReceipt) {
        // An earlier full poll may still be waiting on history or logs.
        receiptRevision += 1
        desk = desk.adopting(receipt)
        actionNotice = ActionNotice(receipt: receipt)
        guard let blocking = receipt.blocking, let snapshot = screen.snapshot, let dns = snapshot.dns else { return }
        desk.spokenLine = AdBlockerVoice.line(
            blocked: dns.blockedToday, total: dns.queriesToday, blockingEnabled: blocking.enabled
        )
        let load = PiholeDeskLoad(
            desk: desk, total: dns.queriesToday, blocked: dns.blockedToday, blockingEnabled: blocking.enabled
        )
        apply(AdBlockerHome.ready(load, now: snapshot.capturedAt))
    }
}
