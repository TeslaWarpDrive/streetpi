import SafariServices
import StreetPiCore
import SwiftUI

struct ServicePageAccess: View {
    let service: PiService
    let source: ServiceReadings.Source
    @State private var browser: PiService?
    @State private var checking = false
    @State private var response: PageCheck?
    @State private var checkedAt: Date?
    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        if let page = service.webPage {
            VStack(alignment: .leading, spacing: Rhythm.line) {
                KickerLabel(text: "From this device")
                Text(page.absoluteString.replacingOccurrences(of: ".", with: ".\u{200B}"))
                    .font(.subheadline.monospaced())
                    .foregroundStyle(palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(page.absoluteString)
                if service.permitsWebAccess(atHome: source == .home, live: source.live) {
                    if let response, let checkedAt {
                        PlainTile(
                            title: "Checked \(checkedAt.formatted(date: .abbreviated, time: .standard))",
                            line: response.detail, theme: .house
                        )
                    }
                    AfterglowTileGrid(spacing: Rhythm.line, minimumColumnWidth: 210, maximumColumns: 2) {
                        LinkTile(
                            title: checking ? "Checking…" : "Test page",
                            line: "Ask for headers without signing in.", symbol: "network", theme: .house
                        ) { checking = true }
                        .disabled(checking || LiveGate.usesFixtures || !LiveReaderGate.opensSockets)
                        LinkTile(
                            title: service.section == .streaming ? "Open dashboard" : "View page",
                            line: "Use Safari inside BetteriHome.", symbol: "safari", theme: .house
                        ) { browser = service }
                        .disabled(LiveGate.usesFixtures || !LiveReaderGate.opensSockets)
                    }
                    .sheet(item: $browser) { _ in
                        DashboardBrowser(page: page)
                    }
                } else {
                    Text(service.section == .streaming
                         ? "Connect at home to test or open this dashboard."
                         : "Reconnect to the Pi to test or open this page.")
                        .foregroundStyle(palette.secondary)
                }
            }
            .task(id: checking) {
                guard checking else { return }
                response = nil
                let result = await ServicePageReader.check(service, source: source)
                if !Task.isCancelled {
                    response = result
                    checkedAt = Date()
                }
                checking = false
            }
            .onChange(of: source) {
                browser = nil
                response = nil
                checking = false
            }
        }
    }
}

private struct DashboardBrowser: UIViewControllerRepresentable {
    let page: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: page)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
