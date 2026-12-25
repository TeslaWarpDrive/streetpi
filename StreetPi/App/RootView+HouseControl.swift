import Foundation
import StreetPiCore

extension RootView {
    func performHouseControl(
        _ control: HouseControl, identity: ManualRefresh.Identity, faceID: FaceIDPrompt,
        connections: SecureConnections
    ) async {
        pending = nil
        // The current tunnel has an HTTP loopback hop. Do not hand it the house credential.
        guard mode == .home, identity == refreshIdentity(), !LiveGate.usesFixtures, LiveReaderGate.opensSockets,
              identity.statusSlug == "house", dwell.current == .home,
              let endpoint = SecureService.houseControl.load(from: connections.store) else {
            connections.result = (control, HouseControlClient.Result.unavailable.notice(for: control))
            return
        }
        let road = liveRoad
        let pi = LivePiholeTransport(http: road.sender, base: road.endpoints.pihole)
        let client = HouseControlClient(
            store: connections.store, send: SecureServiceSession.send,
            kuma: StatusPageLiveTransport(sender: road.sender, base: road.endpoints.uptimeKuma),
            netdata: NetdataLiveTransport(client: road.sender, base: road.endpoints.netdata),
            pi: pi
        )
        connections.result = (control, ActionNotice(
            title: control.title, detail: "Checking with the Pi…", failed: false, pending: true
        ))
        let result = await client.perform(
            control, mode: mode, faceID: faceID,
            current: { @MainActor in
                identity == refreshIdentity() && SecureService.houseControl.load(from: connections.store) == endpoint
            },
            wait: { try await Task.sleep(for: .seconds(10)) }
        )
        connections.result = (control, result.notice(for: control))
        if result == .verified, identity == refreshIdentity() { _ = await readServiceChecks() }
    }
}

private extension HouseControlClient.Result {
    func notice(for control: HouseControl) -> ActionNotice {
        let line: String
        switch self {
        case .verified: line = "A fresh check confirmed the change."
        case .unconfirmed: line = "The change is unconfirmed. Check the latest readings before trying again."
        case .refused: line = "The Pi refused this change."
        case .busy: line = "A backup is already running."
        case .unavailable: line = "Nothing was sent. Check the house control settings and the house status page."
        }
        return ActionNotice(title: control.title, detail: line, failed: self != .verified)
    }
}
