import Foundation
import StreetPiCore

extension RootView {
    func performLive(_ action: HouseholdAction) async {
        let identity = refreshIdentity()
        guard let client = await preparedClient(), identity == refreshIdentity(), pending == action else {
            pending = nil
            actionNotice = ActionNotice(problem: .needsSignIn)
            return
        }
        pending = nil
        actionNotice = ActionNotice(
            title: "Checking the change…", detail: "Waiting for Pi-hole to confirm.", failed: false, pending: true
        )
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
        if receipt.reloadsDesk, !receipt.pending {
            Task { await refreshAdBlocker(true) }
        }
        guard let blocking = receipt.blocking, let snapshot = screen.snapshot,
              let total = snapshot.dns?.queriesToday, let blocked = snapshot.dns?.blockedToday else { return }
        desk.spokenLine = AdBlockerVoice.line(
            blocked: blocked, total: total, blockingEnabled: blocking.enabled
        )
        let load = PiholeDeskLoad(
            desk: desk, total: total, blocked: blocked, blockingEnabled: blocking.enabled
        )
        apply(AdBlockerHome.ready(load, now: snapshot.capturedAt))
    }
}
