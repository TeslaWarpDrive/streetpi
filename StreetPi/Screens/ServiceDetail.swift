import StreetPiCore
import SwiftUI

struct ServiceDetail: View {
    let service: PiService
    let readings: ServiceReadings
    let wide: Bool
    let desk: DNSDesk
    let problem: PiholeProblem?
    let passwordSaved: Bool
    let notice: ActionNotice?
    let onAction: (HouseholdAction) -> Void
    let openDNS: (DNSPage) -> Void
    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        let report = readings.report(service)
        ControlScreen(wide: wide) {
            KickerLabel(text: service.section.rawValue)
            Label(service.rawValue, systemImage: service.symbol)
                .font(.system(.title, design: .rounded).bold())
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(service.purpose)
                .foregroundStyle(palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if service == .piHole {
                ServiceBlocker(
                    readings: readings, desk: desk, problem: problem, passwordSaved: passwordSaved,
                    notice: notice, onAction: onAction, openDNS: openDNS
                )
            }
            if service == .netdata {
                netdata
            } else if service.section != .sites {
                ServiceRefresh(readings: readings)
                if readings.source.live, let advice = report.streamingAdvice {
                    Text(advice)
                        .font(.headline)
                        .foregroundStyle(palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ServiceCheckGrid(report: report, now: readings.now)
            }
            if service.webPage != nil {
                ServicePageAccess(service: service, source: readings.source)
            }
            shortcuts
        }
        .navigationTitle("Service details")
    }

    @ViewBuilder
    private var netdata: some View {
        Text(readings.source.rawValue)
            .font(.headline)
            .foregroundStyle(palette.accent)
        if let machine = readings.machine, machine.hasSignal {
            MachineRings(machine: machine, onOpen: nil)
        } else {
            PlainTile(title: "No readings yet", line: "Pull down to refresh the Pi.", theme: .house)
        }
        destination(.machine(.chart), title: "Explore charts", symbol: "chart.xyaxis.line")
        destination(.machine(.dashboard), title: "Pi overview", symbol: "cpu")
    }

    @ViewBuilder
    private var shortcuts: some View {
        if service == .assistant {
            PlainTile(
                title: "Home controls",
                line: "The house dashboard uses HTTP. Pi Stats won’t send a login over that connection.",
                theme: .house
            )
            destination(.service(.homeKit), title: "HomeKit bridges", symbol: PiService.homeKit.symbol)
            destination(.service(.matter), title: "Matter Server", symbol: PiService.matter.symbol)
        }
        if service.section == .streaming {
            destination(.service(.address), title: "Check the public address", symbol: PiService.address.symbol)
            if service != .proxy {
                destination(.service(.proxy), title: "Check MediaFlow", symbol: PiService.proxy.symbol)
            }
        }
        if service == .unbound {
            destination(.service(.piHole), title: "Check Pi-hole", symbol: PiService.piHole.symbol)
        }
        if service == .piHole {
            destination(.service(.unbound), title: "Check Unbound", symbol: PiService.unbound.symbol)
        }
        if service == .kuma {
            destination(.settings, title: "Check status page settings", symbol: "gearshape")
        }
        if readings.source.live, [.streaming, .monitoring, .smartHome, .remote].contains(service.section) {
            destination(.machine(.containers), title: "Inspect containers", symbol: "shippingbox")
        }
    }

    private func destination(_ path: HomeDestination, title: String, symbol: String) -> some View {
        NavigationLink(value: path) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(palette.accent)
                .controlPlate(theme: .house)
        }
        .buttonStyle(.plain)
    }
}
